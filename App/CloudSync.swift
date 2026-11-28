import Foundation
import WidgetKit

/// Keeps registered pairs and their order in sync between my devices via iCloud key-value storage.
/// The widget reads the App Group copy; this class mirrors iCloud <-> App Group.
enum CloudSync {
    static let changed = Notification.Name("PairsChangedFromCloud")
    private static let keys = ["pairs", "order"]
    private static var cloud: NSUbiquitousKeyValueStore { .default }
    private static var local: UserDefaults { UserDefaults(suiteName: PairStore.group) ?? .standard }

    static func start() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main) { _ in pull() }
        cloud.synchronize()
        if cloud.object(forKey: "pairs") == nil, local.object(forKey: "pairs") != nil {
            push()          // first device with data: seed iCloud
        } else {
            pull()
        }
    }

    /// Call after any local change.
    static func push() {
        if let d = local.data(forKey: "pairs") { cloud.set(d, forKey: "pairs") }
        if let o = local.stringArray(forKey: "order") { cloud.set(o, forKey: "order") }
        cloud.synchronize()
    }

    private static func pull() {
        if let d = cloud.data(forKey: "pairs") { local.set(d, forKey: "pairs") }
        if let o = cloud.array(forKey: "order") as? [String] { local.set(o, forKey: "order") }
        WidgetCenter.shared.reloadAllTimelines()
        NotificationCenter.default.post(name: changed, object: nil)
    }
}
