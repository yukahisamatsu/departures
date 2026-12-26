import CoreLocation
import Foundation

// MARK: - Model

struct Place: Codable, Hashable {
    var name: String
    var lat: Double
    var lon: Double
    var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}

/// Two registered places in one city. Shown when I'm near either of them.
struct Pair: Codable, Hashable, Identifiable {
    var id = UUID()
    var city: String
    var a: Place
    var b: Place
    var line: String? = nil     // optional: only this line (e.g. "9"); nil = any direct line
}

enum PairStore {
    #if BUS22
    static let group = "group.com.yukahisamatsu.buswidget"
    #else
    static let group = "group.com.yukahisamatsu.departures"
    #endif
    private static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func load() -> [Pair] {
        guard let data = defaults.data(forKey: "pairs") else { return [] }
        return (try? JSONDecoder().decode([Pair].self, from: data)) ?? []
    }
    static func save(_ pairs: [Pair]) {
        defaults.set(try? JSONEncoder().encode(pairs), forKey: "pairs")
    }
    static func order() -> [String] { defaults.stringArray(forKey: "order") ?? [] }
    static func setOrder(_ keys: [String]) { defaults.set(keys, forKey: "order") }
}

// MARK: - What the widget should show

enum Selection {
    #if BUS22
    case bus22(Stop)
    #endif
    case pair(from: Place, to: Place, line: String?)
    case nothing
}

/// One row in a city: bus 22 (built in, Den Haag; personal edition only) or a registered pair.
enum Choice: Hashable {
    #if BUS22
    case bus22
    #endif
    case pair(Pair)
    var key: String {
        switch self {
        #if BUS22
        case .bus22: return "bus22"
        #endif
        case .pair(let p): return p.id.uuidString
        }
    }
}

enum Selector {
    static let inCity: CLLocationDistance = 20_000
    static let denHaagName = "Den Haag"
    static let denHaag = CLLocation(latitude: 52.0907, longitude: 4.2995)
    private static let denHaagAliases: Set<String> = ["Den Haag", "'s-Gravenhage", "The Hague"]

    static func cityName(_ raw: String) -> String { denHaagAliases.contains(raw) ? denHaagName : raw }

    /// Cities in list order, each with its rows. The top row of my current city is what the widget shows.
    static func cities(_ pairs: [Pair]) -> [(city: String, choices: [Choice])] {
        #if BUS22
        var order: [String] = [denHaagName]
        var rows: [String: [Choice]] = [denHaagName: [.bus22]]
        #else
        var order: [String] = []
        var rows: [String: [Choice]] = [:]
        #endif
        for p in pairs {
            let c = cityName(p.city)
            if rows[c] == nil { order.append(c); rows[c] = [] }
            rows[c]!.append(.pair(p))
        }
        let rank = Dictionary(PairStore.order().enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return order.map { city in
            (city, rows[city]!.enumerated()
                .sorted { (rank[$0.element.key] ?? 10_000 + $0.offset) < (rank[$1.element.key] ?? 10_000 + $1.offset) }
                .map(\.element))
        }
    }

    /// Save the row order of one city (keys of its choices, top first).
    static func setOrder(_ keys: [String], pairs: [Pair]) {
        var all = cities(pairs).flatMap { $0.choices.map(\.key) }.filter { !keys.contains($0) }
        all.insert(contentsOf: keys, at: 0)
        PairStore.setOrder(all)
    }

    /// The city I'm in: Den Haag (personal edition), or a city with a registered point within 20 km.
    static func currentCity(location: CLLocation?, pairs: [Pair]) -> String? {
        #if BUS22
        guard let loc = location else { return denHaagName }
        #else
        // No location (permission off): fall back to the first city in the list.
        guard let loc = location else { return cities(pairs).first?.city }
        #endif
        var best: (String, CLLocationDistance)?
        for p in pairs {
            for pl in [p.a, p.b] {
                let d = loc.distance(from: pl.location)
                if d <= inCity, d < (best?.1 ?? .infinity) { best = (cityName(p.city), d) }
            }
        }
        #if BUS22
        let dh = loc.distance(from: denHaag)
        if dh <= inCity, dh < (best?.1 ?? .infinity) || best?.0 == denHaagName { return denHaagName }
        #endif
        return best?.0
    }

    static func select(location: CLLocation?, pairs: [Pair]) -> Selection {
        guard let city = currentCity(location: location, pairs: pairs),
              let rows = cities(pairs).first(where: { $0.city == city })?.choices, !rows.isEmpty
        else { return .nothing }
        switch rows[0] {
        #if BUS22
        case .bus22:
            return .bus22(Stops.select(for: location))
        #endif
        case .pair(let p):
            // Leave from whichever of the two places I'm closer to.
            guard let loc = location else { return .pair(from: p.a, to: p.b, line: p.line) }
            return loc.distance(from: p.a.location) <= loc.distance(from: p.b.location)
                ? .pair(from: p.a, to: p.b, line: p.line) : .pair(from: p.b, to: p.a, line: p.line)
        }
    }
}

// MARK: - Transitous (MOTIS 2)

enum Transitous {
    static let base = "https://api.transitous.org/api"

    struct Found: Identifiable, Hashable {
        var id: String { "\(name)|\(lat)|\(lon)" }
        let name: String
        let city: String
        let lat: Double
        let lon: Double
    }

    private static func get(_ path: String, _ query: [URLQueryItem]) async throws -> Data {
        var c = URLComponents(string: base + path)!
        c.queryItems = query
        var req = URLRequest(url: c.url!)
        req.setValue(UserAgent.value, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        return try await URLSession.shared.data(for: req).0
    }

    static func search(_ text: String) async -> [Found] {
        struct Area: Decodable { let name: String; let adminLevel: Double? }
        struct Match: Decodable { let name: String; let lat: Double; let lon: Double; let areas: [Area]? }
        guard let data = try? await get("/v1/geocode", [.init(name: "text", value: text)]),
              let matches = try? JSONDecoder().decode([Match].self, from: data) else { return [] }
        return matches.prefix(8).map { m in
            let areas = m.areas ?? []
            let city = areas.first { $0.adminLevel == 8 }?.name ?? areas.last?.name ?? ""
            return Found(name: m.name, city: city, lat: m.lat, lon: m.lon)
        }
    }

    struct NearStop: Identifiable, Hashable {
        var id: String { name }
        let name: String
        let modes: String       // "Bus", "Tram", "Bus · Tram"
        let lat: Double
        let lon: Double
        let distance: Int       // metres
    }

    /// Stops within ~500 m of a place, closest first, one row per stop name.
    static func stops(near lat: Double, _ lon: Double) async -> [NearStop] {
        struct S: Decodable { let name: String; let lat: Double; let lon: Double; let modes: [String]? }
        let dLat = 0.0045, dLon = 0.0073
        guard let data = try? await get("/v1/map/stops", [
            .init(name: "min", value: "\(lat - dLat),\(lon - dLon)"),
            .init(name: "max", value: "\(lat + dLat),\(lon + dLon)"),
        ]), let list = try? JSONDecoder().decode([S].self, from: data) else { return [] }
        let here = CLLocation(latitude: lat, longitude: lon)
        var byName: [String: (S, Set<String>, Int)] = [:]
        for st in list {
            // "Den Haag, Spui" -> "Spui"
            let short = st.name.split(separator: ",", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) } ?? st.name
            let d = Int(here.distance(from: CLLocation(latitude: st.lat, longitude: st.lon)))
            let modes = Set((st.modes ?? []).map { $0.capitalized })
            if let cur = byName[short] {
                byName[short] = (d < cur.2 ? st : cur.0, cur.1.union(modes), min(d, cur.2))
            } else {
                byName[short] = (st, modes, d)
            }
        }
        return byName.map { name, v in
            NearStop(name: name, modes: v.1.sorted().joined(separator: " · "), lat: v.0.lat, lon: v.0.lon, distance: v.2)
        }
        .filter { $0.distance <= 600 }
        .sorted { $0.distance < $1.distance }
        .prefix(8).map { $0 }
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static func date(_ s: String) -> Date? { iso.date(from: s) ?? isoFrac.date(from: s) }

    /// Next two direct (no transfer) departures from `from` to `to`.
    static func board(from: Place, to: Place, line: String? = nil, now: Date = .now) async throws -> Board {
        struct Leg: Decodable { let mode: String; let routeShortName: String?; let displayName: String?
            let startTime: String; let endTime: String
            /// Since v4 routeShortName is empty when the source has none (some trains); displayName always says something.
            var line: String? { routeShortName.flatMap { $0.isEmpty ? nil : $0 } ?? displayName }
        }
        struct Itinerary: Decodable { let legs: [Leg] }
        struct Plan: Decodable { let itineraries: [Itinerary] }
        // Before v3 maxTransfers is off by one: 0 returns walking only (MOTIS openapi.yaml). Don't go back to v1.
        let data = try await get("/v5/plan", [
            .init(name: "fromPlace", value: "\(from.lat),\(from.lon)"),
            .init(name: "toPlace", value: "\(to.lat),\(to.lon)"),
            .init(name: "maxTransfers", value: "0"),
            .init(name: "numItineraries", value: line == nil ? "6" : "10"),
        ])
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        let deps: [Departure] = plan.itineraries.compactMap { it in
            let transit = it.legs.filter { $0.mode != "WALK" }
            guard transit.count == 1, let leg = transit.first,
                  line == nil || leg.line?.caseInsensitiveCompare(line!) == .orderedSame,
                  let d = date(leg.startTime), let a = date(leg.endTime), d > now.addingTimeInterval(-30)
            else { return nil }
            return Departure(id: "\(leg.line ?? "")-\(leg.startTime)", departure: d, arrival: a,
                             line: leg.line)
        }
        .sorted { $0.departure < $1.departure }
        var seen = Set<String>()
        let unique = deps.filter { seen.insert($0.id).inserted }
        return Board(line: unique.first?.line ?? "", direction: to.name,
                     departures: Array(unique.prefix(2)), altStop: nil, fetchedAt: now)
    }
}

/// Fetch whatever the widget/app should show right now. nil board + hidden = show nothing.
enum Loader {
    static func load(location: CLLocation?) async -> (board: Board?, hidden: Bool) {
        switch Selector.select(location: location, pairs: PairStore.load()) {
        case .nothing: return (nil, true)
        #if BUS22
        case .bus22(let stop): return (try? await OVapi.board(for: stop), false)
        #endif
        case .pair(let from, let to, let line): return (try? await Transitous.board(from: from, to: to, line: line), false)
        }
    }
}
