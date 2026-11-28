import Foundation

/// Ses kontrolü yapılan tek bir uygulamayı temsil eden değer tipli (Value Type) model.
struct AudioApp: Identifiable, Equatable, Sendable {
    let id: pid_t
    let name: String
    let bundleIdentifier: String
    var volume: Float
    var isMuted: Bool
    var lastNonZeroVolume: Float
    var audioObjectIDs: [UInt32]
    var isPlayingAudio: Bool
    let mockSymbolName: String?
    let mockTintHex: UInt32?

    init(
        id: pid_t,
        name: String,
        bundleIdentifier: String,
        volume: Float,
        isMuted: Bool = false,
        lastNonZeroVolume: Float? = nil,
        audioObjectIDs: [UInt32] = [],
        isPlayingAudio: Bool = false,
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
        self.audioObjectIDs = audioObjectIDs
        self.isPlayingAudio = isPlayingAudio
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

/// Motorlar arasında tekrar etmemek için ortak ses / susturma durum yapısı.
struct AppVolumeState: Equatable, Sendable {
    var volume: Float
    var isMuted: Bool
    var lastNonZeroVolume: Float

    init(volume: Float = 1.0, isMuted: Bool = false, lastNonZeroVolume: Float? = nil) {
        let clamped = AudioApp.clamp(volume)
        self.volume = clamped
        self.isMuted = isMuted
        self.lastNonZeroVolume = AudioApp.clamp(lastNonZeroVolume ?? (clamped > 0 ? clamped : 0.8))
    }

    mutating func setVolume(_ newVolume: Float) {
        let clamped = AudioApp.clamp(newVolume)
        volume = clamped
        if clamped > 0 {
            lastNonZeroVolume = clamped
            isMuted = false
        } else {
            isMuted = true
        }
    }

    mutating func setMuted(_ muted: Bool) {
        isMuted = muted
        if !muted && volume == 0 {
            volume = lastNonZeroVolume > 0 ? lastNonZeroVolume : 0.5
        }
    }

    mutating func reset() {
        volume = 1.0
        lastNonZeroVolume = 1.0
        isMuted = false
    }
}
