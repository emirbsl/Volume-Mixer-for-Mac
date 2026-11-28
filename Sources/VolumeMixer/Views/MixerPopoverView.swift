import AppKit
import SwiftUI

/// Menü çubuğundaki iPod ikonuna tıklandığında açılan ana Volume Mixer paneli.
struct MixerPopoverView: View {
    @Bindable var viewModel: MixerViewModel
    @State private var isPopoverVisible = false

    var body: some View {
        Group {
            if viewModel.isShowingSettings {
                SettingsPanelView(viewModel: viewModel)
            } else {
                mixerContent
            }
        }
        .frame(width: 320)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.22)
            }
        )
        .preferredColorScheme(.dark)
        .onAppear {
            isPopoverVisible = true
            viewModel.refreshApps()
        }
        .onDisappear {
            isPopoverVisible = false
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            isPopoverVisible = true
            viewModel.refreshApps()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            isPopoverVisible = false
        }
        .task(id: isPopoverVisible) {
            guard isPopoverVisible else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                viewModel.refreshApps()
            }
        }
    }

    private var mixerContent: some View {
        VStack(spacing: 0) {
            header
            divider

            if viewModel.apps.isEmpty {
                Color.clear
                    .frame(height: 12)
            } else if viewModel.apps.count > 5 {
                ScrollView {
                    appRowsList
                }
                .frame(maxHeight: 340)
            } else {
                appRowsList
            }

            divider
            footer
        }
    }

    private var appRowsList: some View {
        VStack(spacing: 14) {
            ForEach(viewModel.apps) { app in
                AppVolumeRowView(
                    app: app,
                    onVolumeChange: { newValue in
                        viewModel.updateVolume(for: app.id, to: newValue)
                    },
                    onToggleMute: {
                        viewModel.toggleMute(for: app.id)
                    }
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var header: some View {
        HStack {
            Image(systemName: "ipod")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.85))
                .frame(width: 18, alignment: .leading)

            Spacer()

            Text("Volume Mixer")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.75))

            Spacer()

            Color.clear
                .frame(width: 18, height: 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button {
                viewModel.isShowingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
            .buttonStyle(.plain)
            .help("Ayarlar")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(height: 1)
    }
}
