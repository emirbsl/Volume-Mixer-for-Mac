import AppKit
import SwiftUI

/// Açılır panel içindeki Ayarlar görünümü. Ayrı bir uygulama penceresine ihtiyaç duymadan
/// başlangıç tercihlerini, motor bilgisini ve çıkışı yönetir.
struct SettingsPanelView: View {
    @Bindable var viewModel: MixerViewModel

    var body: some View {
        VStack(spacing: 0) {
            header
            divider

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Mac açıldığında başlat", isOn: $viewModel.launchAtLoginPlaceholder)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.92))

                    Text("Faz 5'te SMAppService ile aktif edilecek")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.5))
                }

                HStack {
                    Text("Ses Motoru")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.85))
                    Spacer()
                    Text(viewModel.engineDisplayName)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.6))
                }

                if let errorMessage = viewModel.lastErrorMessage {
                    Text(errorMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orange.opacity(0.95))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    viewModel.resetAllVolumes()
                } label: {
                    Text("Tüm Sesleri %100 Yap")
                        .font(.system(size: 12.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.25))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            divider

            HStack {
                Spacer()
                Button(role: .destructive) {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Text("Volume Mixer'dan Çık")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.red.opacity(0.9))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private var header: some View {
        HStack {
            Button {
                viewModel.isShowingSettings = false
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Geri")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(Color.white.opacity(0.82))
            }
            .buttonStyle(.plain)

            Spacer()

            Text("Ayarlar")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.75))

            Spacer()

            // Başlığı görsel olarak tam ortalamak için dengeleyici boşluk
            Color.clear
                .frame(width: 42, height: 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(height: 1)
    }
}
