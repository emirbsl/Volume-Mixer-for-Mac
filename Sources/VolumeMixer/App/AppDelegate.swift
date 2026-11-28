import AppKit

/// Uygulamanın Dock'ta görünmeden yalnızca üst menü çubuğunda (Menu Bar) yaşamasını
/// ve kapanırken tüm aktif ses musluklarını temizlemesini sağlar.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var onTerminate: (@MainActor () -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        onTerminate?()
    }
}
