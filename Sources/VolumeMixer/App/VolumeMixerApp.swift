import SwiftUI

@main
struct VolumeMixerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = MixerViewModel(engine: CoreAudioEngine())

    var body: some Scene {
        MenuBarExtra {
            MixerPopoverView(viewModel: viewModel)
                .onAppear {
                    appDelegate.onTerminate = {
                        viewModel.shutdown()
                    }
                }
        } label: {
            Image(systemName: "ipod")
                .accessibilityLabel("Volume Mixer")
        }
        .menuBarExtraStyle(.window)
    }
}
