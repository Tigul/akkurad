import Foundation
import RadProtokoll
import UIKit

/// Gemeinsamer Speicher von App und Widget (App Group).
enum BikeStore {
    static let widgetKind = "AkkuradWidget"
    private static let baseGroup = "group.de.akkurad.app"
    private static let key = "snapshot"

    /// SideStore und AltStore benennen die App Group beim Signieren um. Der gültige
    /// Name steht im Provisioning-Profil, das App und Widget jeweils mitbringen.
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

    /// `false`: Das Widget kann die Werte der App nicht lesen.
    static var isShared: Bool { defaults != nil }

    static func load() -> BikeSnapshot? {
        guard let data = (defaults ?? .standard).data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(BikeSnapshot.self, from: data)
    }

    static func save(_ snapshot: BikeSnapshot?) {
        let data = snapshot.flatMap { try? JSONEncoder().encode($0) }
        (defaults ?? .standard).set(data, forKey: key)
    }

    // MARK: Foto des Rads

    private static var photoURL: URL {
        let folder = groupID.flatMap {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        } ?? URL.documentsDirectory
        return folder.appendingPathComponent("rad.png")
    }

    static func loadPhoto() -> UIImage? {
        UIImage(contentsOfFile: photoURL.path)
    }

    /// `nil` löscht das Foto.
    static func savePhoto(_ png: Data?) {
        if let png {
            // Das Widget muss es auch bei gesperrtem iPhone lesen können.
            try? png.write(to: photoURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            try? FileManager.default.removeItem(at: photoURL)
        }
    }

    private static func groupsInProfile() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return ProfileParser.appGroups(in: data)
    }
}

/// Liest die App Groups aus dem Klartext-Plist in einem Provisioning-Profil.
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
