import SwiftUI

/// macOS mikser tasarımına uygun özel sürüklenebilir ses kaydırıcısı.
struct VolumeSlider: View {
    @Binding var value: Float

    private let trackHeight: CGFloat = 4
    private let thumbDiameter: CGFloat = 14
    private let hitTargetHeight: CGFloat = 20

    var body: some View {
        GeometryReader { geometry in
            let totalWidth = max(geometry.size.width, thumbDiameter)
            let usableWidth = max(totalWidth - thumbDiameter, 1)
            let clamped = CGFloat(AudioApp.clamp(value))
            let thumbOffset = clamped * usableWidth
            let fillWidth = thumbOffset + (thumbDiameter / 2)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(Color.white.opacity(0.62))
                    .frame(width: min(max(fillWidth, 0), totalWidth), height: trackHeight)

                Circle()
                    .fill(Color(white: 0.78))
                    .frame(width: thumbDiameter, height: thumbDiameter)
                    .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
                    .offset(x: thumbOffset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        updateValue(at: gesture.location.x, totalWidth: totalWidth)
                    }
            )
        }
        .frame(height: hitTargetHeight)
    }

    private func updateValue(at locationX: CGFloat, totalWidth: CGFloat) {
        let usableWidth = max(totalWidth - thumbDiameter, 1)
        let normalized = (locationX - (thumbDiameter / 2)) / usableWidth
        value = AudioApp.clamp(Float(normalized))
    }
}
