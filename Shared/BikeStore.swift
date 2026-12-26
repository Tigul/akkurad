import Foundation
import BikeKit

/// Storage shared by the app and the widget (app group).
enum BikeStore {
    static let widgetKind = "AkkuradWidget"
    private static let baseGroup = "group.de.akkurad.app"
    private static let key = "snapshot"

    /// SideStore and AltStore rename the app group when signing. The valid name is in
    /// the provisioning profile that the app and the widget each ship with.
    private static let groupID: String? = {
        var candidates = [baseGroup]
        candidates += Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        candidates += groupsInProfile()
        return candidates.last {
            $0.hasPrefix(baseGroup)
                && FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
        }
    }()

    private static let defaults = groupID.flatMap { UserDefaults(suiteName: $0) }

    /// `false`: the widget cannot read the app's values.
    static var isShared: Bool { defaults != nil }

    static func load() -> BikeSnapshot? {
        guard let data = (defaults ?? .standard).data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(BikeSnapshot.self, from: data)
    }

    static func save(_ snapshot: BikeSnapshot?) {
        let data = snapshot.flatMap { try? JSONEncoder().encode($0) }
        (defaults ?? .standard).set(data, forKey: key)
    }

    private static func groupsInProfile() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return ProfileParser.appGroups(in: data)
    }
}

/// Reads the app groups from the plain-text plist inside a provisioning profile.
enum ProfileParser {
    static func appGroups(in data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}
