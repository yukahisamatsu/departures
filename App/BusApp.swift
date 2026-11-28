import SwiftUI
import WidgetKit

@main
struct BusApp: App {
    init() {
        CloudSync.start()
        #if BUS22
        AutoStart.shared.run()
        #endif
    }
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var board: Board?
    @State private var hidden = false
    @State private var pairs = PairStore.load()
    @State private var adding = false
    @State private var editing: Pair?
    @State private var location = OneShotLocation()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: .now, by: 15)) { ctx in
                        BoardView(board: board, now: ctx.date, hidden: hidden)
                            .padding(14)
                            .frame(width: 170, height: 170)
                            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 22))
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                if Selector.cities(pairs).isEmpty {
                    Section {
                        Text("Tap + to add two places you travel between. The widget shows the next direct connections from whichever one you're closer to.")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(Selector.cities(pairs), id: \.city) { group in
                    Section(group.city) {
                        ForEach(group.choices, id: \.key) { choice in
                            Button {
                                if case .pair(let p) = choice { editing = p }
                            } label: { row(choice) }
                            .foregroundStyle(.primary)
                            .deleteDisabled(true)
                        }
                        .onMove { from, to in
                            var keys = group.choices.map(\.key)
                            keys.move(fromOffsets: from, toOffset: to)
                            Selector.setOrder(keys, pairs: pairs); changed()
                        }
                    }
                }
                Section {
                    // Transitous usage policy: link its sources page; OpenStreetMap attribution.
                    Link("Data: Transitous and its sources", destination: URL(string: "https://transitous.org/sources/")!)
                    Link("Map data © OpenStreetMap contributors", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                }
                .font(.footnote)
                .deleteDisabled(true)
                .moveDisabled(true)
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Departures")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $adding) {
                PairEditor(pair: nil) { pair in pairs.append(pair); PairStore.save(pairs); changed() }
            }
            .sheet(item: $editing) { p in
                PairEditor(pair: p, onSave: { new in
                    if let i = pairs.firstIndex(where: { $0.id == new.id }) { pairs[i] = new }
                    PairStore.save(pairs); changed()
                }, onDelete: {
                    pairs.removeAll { $0.id == p.id }
                    PairStore.save(pairs); changed()
                })
            }
        }
        .task { location.requestPermission(); await refresh() }
        .refreshable { await refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refresh() } } }
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.changed)) { _ in
            pairs = PairStore.load(); Task { await refresh() }
        }
    }

    @ViewBuilder private func row(_ c: Choice) -> some View {
        switch c {
        #if BUS22
        case .bus22: Text(Stops.rowLabel)
        #endif
        case .pair(let p): Text("\(p.line.map { "\($0)  " } ?? "")\(p.a.name) ↔ \(p.b.name)")
        }
    }

    private func changed() {
        CloudSync.push()
        pairs = PairStore.load()
        Task { await refresh() }
    }

    private func refresh() async {
        let r = await Loader.load(location: await location.current())
        board = r.board; hidden = r.hidden
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Add a new pair, or edit / delete an existing one.
struct PairEditor: View {
    let pair: Pair?
    var onSave: (Pair) -> Void
    var onDelete: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var a: Transitous.Found?
    @State private var b: Transitous.Found?
    @State private var nameA = ""
    @State private var nameB = ""
    @State private var stopA: Transitous.NearStop?
    @State private var stopB: Transitous.NearStop?
    @State private var line = ""

    init(pair: Pair?, onSave: @escaping (Pair) -> Void, onDelete: (() -> Void)? = nil) {
        self.pair = pair; self.onSave = onSave; self.onDelete = onDelete
        if let p = pair {
            _a = State(initialValue: .init(name: p.a.name, city: p.city, lat: p.a.lat, lon: p.a.lon))
            _b = State(initialValue: .init(name: p.b.name, city: p.city, lat: p.b.lat, lon: p.b.lon))
            _nameA = State(initialValue: p.a.name)
            _nameB = State(initialValue: p.b.name)
            _line = State(initialValue: p.line ?? "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                PlacePicker(title: "From", found: $a, name: $nameA, stop: $stopA)
                PlacePicker(title: "To", found: $b, name: $nameB, stop: $stopB)
                Section {
                    Button("Swap From and To") {
                        swap(&a, &b); swap(&nameA, &nameB); swap(&stopA, &stopB)
                    }
                    LabeledContent("Line") {
                        TextField("Any", text: $line).multilineTextAlignment(.trailing)
                    }
                }
                if let onDelete {
                    Section {
                        Button("Delete", role: .destructive) { onDelete(); dismiss() }
                    }
                }
            }
            .navigationTitle(pair == nil ? "New pair" : "Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let a, let b else { return }
                        let l = line.trimmingCharacters(in: .whitespaces)
                        onSave(Pair(id: pair?.id ?? UUID(),
                                    city: Selector.cityName(a.city),
                                    a: Place(name: nameA, lat: stopA?.lat ?? a.lat, lon: stopA?.lon ?? a.lon),
                                    b: Place(name: nameB, lat: stopB?.lat ?? b.lat, lon: stopB?.lon ?? b.lon),
                                    line: l.isEmpty ? nil : l))
                        dismiss()
                    }
                    .disabled(a == nil || b == nil || nameA.isEmpty || nameB.isEmpty)
                }
            }
        }
    }
}

private struct PlacePicker: View {
    let title: String
    @Binding var found: Transitous.Found?
    @Binding var name: String
    @Binding var stop: Transitous.NearStop?
    @State private var nearby: [Transitous.NearStop] = []
    @State private var query = ""
    @State private var results: [Transitous.Found] = []
    @FocusState private var nameFocused: Bool

    var body: some View {
        Section(title) {
            if let f = found {
                Text("\(f.name), \(f.city)").font(.footnote).foregroundStyle(.secondary)
                LabeledContent("Name") {
                    TextField("", text: $name).focused($nameFocused)
                }
                Picker("Stop", selection: $stop) {
                    Text("Any nearby").tag(Transitous.NearStop?.none)
                    ForEach(nearby) { s in
                        Text("\(s.name)  \(s.modes) · \(s.distance) m").tag(Optional(s))
                    }
                }
                .pickerStyle(.inline)
                .task(id: f) { nearby = await Transitous.stops(near: f.lat, f.lon) }
                Button("Change") { found = nil; name = ""; stop = nil; nearby = [] }
            } else {
                TextField("Search", text: $query)
                    .autocorrectionDisabled()
                    .task(id: query) {
                        try? await Task.sleep(for: .milliseconds(400))
                        results = query.count < 3 ? [] : await Transitous.search(query)
                    }
                ForEach(results) { r in
                    Button { found = r; name = ""; query = ""; results = []; nameFocused = true } label: {
                        VStack(alignment: .leading) {
                            Text(r.name)
                            Text(r.city).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
    }
}
