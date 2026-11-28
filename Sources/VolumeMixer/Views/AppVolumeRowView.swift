import AppKit
import SwiftUI

/// Tek bir uygulamanın gerçek macOS ikonunu (veya önizleme rozetini), adını,
/// aktif ses göstergesini, ses kaydırıcısını ve yüzde etiketini gösterir.
struct AppVolumeRowView: View {
    let app: AudioApp
    let onVolumeChange: (Float) -> Void
    let onToggleMute: () -> Void

    var body: some View {
        let isEffectivelySilent = app.isMuted || app.effectiveVolume == 0

        HStack(alignment: .center, spacing: 12) {
            Button(action: onToggleMute) {
                appIconView(dimmed: isEffectivelySilent)
            }
            .buttonStyle(.plain)
            .help(app.isMuted ? "Sesi Aç" : "Sustur")

            VStack(alignment: .leading, spacing: 5) {
                Text(app.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(1)

                HStack(spacing: 10) {
                    VolumeSlider(
                        value: Binding(
                            get: { app.effectiveVolume },
                            set: { onVolumeChange($0) }
                        )
                    )

                    Text("%\(app.displayPercentage)")
                        .font(.system(size: 12, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.78))
                        .frame(width: 40, alignment: .trailing)
                }
            }
        }
    }

    @ViewBuilder
    private func appIconView(dimmed: Bool) -> some View {
        if let runningIcon = NSRunningApplication(processIdentifier: app.id)?.icon {
            Image(nsImage: runningIcon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .opacity(dimmed ? 0.55 : 1.0)
        } else {
            mockIconBadge(dimmed: dimmed)
        }
    }

    private func mockIconBadge(dimmed: Bool) -> some View {
        let tint = Color(hex: app.mockTintHex ?? 0x6E6E73)
        let symbol = app.mockSymbolName ?? "app.fill"

        return ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.gradient)

            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: 34, height: 34)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        )
        .opacity(dimmed ? 0.55 : 1.0)
    }
}

private extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}
