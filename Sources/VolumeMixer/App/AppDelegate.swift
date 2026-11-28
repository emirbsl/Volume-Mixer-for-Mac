import AppKit
import SwiftUI

/// Uygulamanın Dock'ta görünmeden yalnızca üst menü çubuğunda (`NSStatusItem` + `NSPopover`)
/// yaşamasını ve kapanırken tüm aktif ses musluklarını temizlemesini sağlar.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let viewModel = MixerViewModel(engine: CoreAudioEngine())
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var hostingController: NSHostingController<MixerPopoverView>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self

        let rootView = MixerPopoverView(
            viewModel: viewModel,
            onLayoutChange: { [weak self] in
                self?.updatePopoverSize()
            }
        )
        let controller = NSHostingController(rootView: rootView)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        hostingController = controller

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let icon = NSImage(systemSymbolName: "ipod", accessibilityDescription: "Volume Mixer")
            icon?.isTemplate = true
            button.image = icon
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel.shutdown()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            viewModel.refreshApps()
            updatePopoverSize()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updatePopoverSize() {
        guard let controller = hostingController else { return }
        let targetSize = controller.sizeThatFits(in: CGSize(width: 320, height: 600))
        popover.contentSize = NSSize(width: 320, height: max(targetSize.height, 80))
    }

    // MARK: - NSPopoverDelegate

    func popoverWillShow(_ notification: Notification) {
        viewModel.isPopoverVisible = true
        viewModel.refreshApps()
        updatePopoverSize()
    }

    func popoverDidClose(_ notification: Notification) {
        viewModel.isPopoverVisible = false
        viewModel.isShowingSettings = false
    }
}
