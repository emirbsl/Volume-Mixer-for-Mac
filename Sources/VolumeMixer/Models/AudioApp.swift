import Foundation

/// Ses kontrolü yapılan tek bir uygulamayı temsil eden değer tipli (Value Type) model.
struct AudioApp: Identifiable, Equatable, Sendable {
    let id: pid_t
    let name: String
    let bundleIdentifier: String
    var volume: Float
    var isMuted: Bool
    var lastNonZeroVolume: Float
    let mockSymbolName: String?
    let mockTintHex: UInt32?

    init(
        id: pid_t,
        name: String,
        bundleIdentifier: String,
        volume: Float,
        isMuted: Bool = false,
        lastNonZeroVolume: Float? = nil,
        mockSymbolName: String? = nil,
        mockTintHex: UInt32? = nil
    ) {
        let clampedVolume = Self.clamp(volume)
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.volume = clampedVolume
        self.isMuted = isMuted
        self.lastNonZeroVolume = Self.clamp(lastNonZeroVolume ?? (clampedVolume > 0 ? clampedVolume : 0.8))
        self.mockSymbolName = mockSymbolName
        self.mockTintHex = mockTintHex
    }

    /// Susturulmuşsa 0.0, değilse geçerli ses seviyesini döndürür.
    var effectiveVolume: Float {
        isMuted ? 0.0 : volume
    }

    /// Arayüzde gösterilecek tam sayı yüzde değeri (0...100).
    var displayPercentage: Int {
        Int((effectiveVolume * 100).rounded())
    }

    /// Ses değerini güvenli [0.0, 1.0] aralığına sınırlar.
    static func clamp(_ value: Float) -> Float {
        min(max(value, 0.0), 1.0)
    }
}
