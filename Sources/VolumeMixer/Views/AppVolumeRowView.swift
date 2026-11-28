import AppKit
import SwiftUI

/// Tek bir uygulamanın gerçek macOS ikonunu (susturulunca saydam susturma simgesiyle),
/// adını, ses kaydırıcısını ve yüzde etiketini gösterir.
struct AppVolumeRowView: View {
    let app: AudioApp
    let onVolumeChange: (Float) -> Void
    let onToggleMute: () -> Void

    var body: some View {
        let isEffectivelySilent = app.isMuted || app.effectiveVolume == 0

        HStack(alignment: .center, spacing: 12) {
            Button(action: onToggleMute) {
                appIconView(dimmed: isEffectivelySilent)
                    .contentShape(Rectangle())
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

    private func appIconView(dimmed: Bool) -> some View {
        ZStack {
            Group {
                if let runningIcon = NSRunningApplication(processIdentifier: app.id)?.icon {
                    Image(nsImage: runningIcon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    mockIconBadge
                }
            }
            .opacity(dimmed ? 0.48 : 1.0)

            if dimmed {
                Color.black.opacity(0.24)

                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.84))
                    .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 0.5)
            }
        }
        .frame(width: 34, height: 34)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(.easeInOut(duration: 0.14), value: dimmed)
    }

    private var mockIconBadge: some View {
        let tint = Color(hex: app.mockTintHex ?? 0x6E6E73)
        let symbol = app.mockSymbolName ?? "app.fill"

        return ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.gradient)

            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        )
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
