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

/// When iOS wakes the app in the background for Bluetooth, there is no window.
/// So the connection has to start here.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = BikeManager.shared
        return true
    }
}
