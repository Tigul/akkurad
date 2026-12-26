import SwiftUI

@main
struct AkkuradApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(BikeManager.shared)
        }
    }
}

/// Weckt iOS die App wegen Bluetooth im Hintergrund, gibt es kein Fenster.
/// Die Verbindung muss darum schon hier starten.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = BikeManager.shared
        return true
    }
}
