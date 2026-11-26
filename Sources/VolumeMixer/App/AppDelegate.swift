import AppKit

/// Uygulamanın Dock'ta görünmeden yalnızca üst menü çubuğunda (Menu Bar) yaşamasını sağlar.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
