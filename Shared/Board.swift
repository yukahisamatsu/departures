import Foundation

struct Departure: Identifiable, Equatable {
    let id: String
    let departure: Date
    let arrival: Date?
    var line: String? = nil     // set for point pairs, where the line can differ per departure
}

struct Board: Equatable {
    let line: String
    let direction: String
    let departures: [Departure]   // next running buses, soonest first
    let altStop: String?          // set when departures are from a nearby stop, not the usual one
    let fetchedAt: Date
}
