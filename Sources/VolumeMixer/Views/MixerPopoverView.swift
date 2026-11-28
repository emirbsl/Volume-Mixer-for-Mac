import SwiftUI

/// Menü çubuğundaki iPod ikonuna tıklandığında açılan ana Volume Mixer paneli.
struct MixerPopoverView: View {
    @Bindable var viewModel: MixerViewModel
    var onLayoutChange: (() -> Void)? = nil
    @State private var isSettingsHovered = false

    var body: some View {
        Group {
            if viewModel.isShowingSettings {
                SettingsPanelView(viewModel: viewModel)
            } else {
                mixerContent
            }
        }
        .frame(width: 320, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: viewModel.isShowingSettings) { _, _ in
            scheduleLayoutSync()
        }
        .onChange(of: viewModel.apps.count) { _, _ in
            scheduleLayoutSync()
        }
        .onChange(of: viewModel.lastErrorMessage) { _, _ in
            scheduleLayoutSync()
        }
        .task(id: viewModel.isPopoverVisible) {
            guard viewModel.isPopoverVisible else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                viewModel.refreshApps()
            }
        }
    }

    private func scheduleLayoutSync() {
        Task { @MainActor in
            onLayoutChange?()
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
                    .foregroundStyle(Color.white.opacity(isSettingsHovered ? 0.95 : 0.75))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(isSettingsHovered ? 0.12 : 0))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isSettingsHovered = $0 }
            .help("Ayarlar")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(height: 1)
    }
}
