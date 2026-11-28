import WidgetKit
import SwiftUI

struct BusEntry: TimelineEntry {
    let date: Date
    let board: Board?
    var hidden = false
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> BusEntry {
        let now = Date()
        #if BUS22
        let line = "22", direction = "Home"
        #else
        let line = "9", direction = "Centraal"
        #endif
        return BusEntry(date: now, board: Board(
            line: line, direction: direction,
            departures: [
                Departure(id: "a", departure: now.addingTimeInterval(360), arrival: now.addingTimeInterval(1260)),
                Departure(id: "b", departure: now.addingTimeInterval(1260), arrival: nil)
            ],
            altStop: nil, fetchedAt: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (BusEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        Task { let r = await load(); completion(BusEntry(date: .now, board: r.board, hidden: r.hidden)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BusEntry>) -> Void) {
        Task {
            let r = await load()
            let board = r.board
            let now = Date()
            // One entry per minute so the minutes count down between fetches.
            let start = Calendar.current.dateInterval(of: .minute, for: now)?.start ?? now
            let entries = (0..<30).map { i in
                BusEntry(date: i == 0 ? now : start.addingTimeInterval(Double(i) * 60), board: board, hidden: r.hidden)
            }
            // Ask for fresh data after 5 minutes; iOS decides the actual time.
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(300))))
        }
    }

    @MainActor
    private func load() async -> (board: Board?, hidden: Bool) {
        await Loader.load(location: await OneShotLocation().current())
    }
}

struct BusWidgetView: View {
    let entry: BusEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            #if BUS22
            // Tapping starts the Live Activity on iPhone; on iPad it just opens the app.
            if UIDevice.current.userInterfaceIdiom == .phone {
                Button(intent: StartBusActivity()) { board }
                    .buttonStyle(.plain)
            } else {
                board
            }
            #else
            board
            #endif
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var board: some View {
        BoardView(board: entry.board, now: entry.date, hidden: entry.hidden, wide: family == .systemMedium)
    }
}

@main
struct BusWidgetBundle: WidgetBundle {
    var body: some Widget {
        BusWidget()
        #if BUS22
        BusLiveActivity()
        #endif
    }
}

struct BusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BusWidget", provider: Provider()) { entry in
            BusWidgetView(entry: entry)
        }
        .configurationDisplayName("Departures")
        .description("Next two departures")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
