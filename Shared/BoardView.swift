import SwiftUI

/// The small-widget layout. Shared so the app can show the same thing.
struct BoardView: View {
    let board: Board?
    let now: Date
    var hidden = false
    var wide = false            // Medium widget: two buses side by side

    private static let hm: DateFormatter = {
        let f = DateFormatter()
        #if BUS22
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        #else
        f.timeZone = .autoupdatingCurrent   // any city in Europe: Lisbon and Athens are not on Amsterdam time
        #endif
        f.dateFormat = "HH:mm"
        return f
    }()

    private func minutes(_ d: Date) -> Int { max(0, Int((d.timeIntervalSince(now) / 60).rounded(.down))) }

    var body: some View {
        if hidden { Color.clear } else if wide { wideContent } else { content }
    }

    private var wideContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 0)
            if upcoming.isEmpty {
                Text(board == nil ? "No data" : "No departures")
                    .font(.system(size: 15)).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(upcoming.prefix(2).enumerated()), id: \.element.id) { i, d in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                (Text("\(minutes(d.departure))")
                                    .font(.system(size: 34, weight: .medium))
                                 + Text(" min").font(.system(size: 15)))
                                if i > 0, let l = d.line, l != upcoming[0].line {
                                    Text(l).font(.system(size: 13)).foregroundStyle(.secondary)
                                }
                            }
                            HStack(spacing: 4) {
                                Text(Self.hm.string(from: d.departure))
                                if let a = d.arrival {
                                    Text("→").foregroundStyle(.secondary)
                                    Text(Self.hm.string(from: a)).foregroundStyle(.secondary)
                                }
                            }
                            .font(.system(size: 13))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Spacer(minLength: 0)

            if let first = upcoming.first {
                HStack(alignment: .center) {
                    (Text("\(minutes(first.departure))")
                        .font(.system(size: 34, weight: .medium))
                     + Text(" min").font(.system(size: 15)))
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Self.hm.string(from: first.departure))
                        if let a = first.arrival {
                            Text(Self.hm.string(from: a)).foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 13))
                }
            } else {
                Text(board == nil ? "No data" : "No departures")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if upcoming.count > 1 {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(minutes(upcoming[1].departure)) min").font(.system(size: 15))
                    Spacer(minLength: 4)
                    if let l = upcoming[1].line, l != upcoming[0].line {
                        Text(l).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    Text(Self.hm.string(from: upcoming[1].departure)).font(.system(size: 13))
                }
            } else {
                Text(" ").font(.system(size: 15))
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var header: some View {
        Text(board.map { "\($0.line) → \($0.direction)" } ?? " ")
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
    }

    /// Drop buses that have already left by the time this frame is shown.
    private var upcoming: [Departure] {
        (board?.departures ?? []).filter { $0.departure > now.addingTimeInterval(-30) }
    }
}
