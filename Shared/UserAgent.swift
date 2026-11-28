import Foundation

/// Sent with every request (Transitous usage policy: app name, version and a way of contact).
/// The contact comes from the CONTACT_EMAIL build setting (project.yml -> Info.plist "ContactEmail");
/// without it, the public repo URL is used.
enum UserAgent {
    static let repo = "https://github.com/yukahisamatsu/departures"
    static let contact: String = {
        let c = (Bundle.main.object(forInfoDictionaryKey: "ContactEmail") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        return c.isEmpty || c.hasPrefix("$(") ? repo : c
    }()
    static let value: String = {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        #if BUS22
        return "BusWidget/\(v) (iOS; personal; \(contact))"
        #else
        return "Departures/\(v) (iOS; \(contact))"
        #endif
    }()
}
