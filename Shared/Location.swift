import CoreLocation

/// One-shot location fetch usable from both the app and the widget.
/// Runs on the main actor so CLLocationManager delegate callbacks are delivered,
/// and never waits longer than `timeout` (falls back to the last known location).
@MainActor
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func current(timeout: TimeInterval = 5) async -> CLLocation? {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            return manager.location
        }
        return await withCheckedContinuation { c in
            continuation = c
            manager.requestLocation()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(timeout))
                self.finish(self.manager.location)
            }
        }
    }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    private func finish(_ loc: CLLocation?) {
        continuation?.resume(returning: loc)
        continuation = nil
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        let loc = locs.last
        Task { @MainActor in self.finish(loc) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(self.manager.location) }
    }
}
