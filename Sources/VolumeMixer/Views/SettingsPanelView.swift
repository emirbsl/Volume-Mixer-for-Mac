import AppKit
import SwiftUI

/// Açılır panel içindeki Ayarlar görünümü. Ayrı bir uygulama penceresine ihtiyaç duymadan
/// başlangıç tercihlerini, motor bilgisini ve çıkışı yönetir.
struct SettingsPanelView: View {
    @Bindable var viewModel: MixerViewModel
    @State private var isBackHovered = false
    @State private var isQuitHovered = false

    var body: some View {
        VStack(spacing: 0) {
            header
            divider

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Mac açıldığında başlat")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.92))
                        Spacer()
                        Toggle("Mac açıldığında başlat", isOn: $viewModel.launchAtLoginPlaceholder)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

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

                HStack(spacing: 8) {
                    Text("Çıkış Cihazı")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.85))
                    Spacer()
                    Text(viewModel.currentOutputDeviceName)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if let errorMessage = viewModel.lastErrorMessage {
                    Text(errorMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orange.opacity(0.95))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            divider

            Button(role: .destructive) {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("Volume Mixer'dan Çık")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.red.opacity(isQuitHovered ? 1.0 : 0.9))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.red.opacity(isQuitHovered ? 0.14 : 0))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isQuitHovered = $0 }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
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
                .foregroundStyle(Color.white.opacity(isBackHovered ? 1.0 : 0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(isBackHovered ? 0.12 : 0))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isBackHovered = $0 }

            Spacer()

            Text("Ayarlar")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.75))

            Spacer()

            // Başlığı görsel olarak tam ortalamak için dengeleyici boşluk
            Color.clear
                .frame(width: 58, height: 1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(height: 1)
    }
}
