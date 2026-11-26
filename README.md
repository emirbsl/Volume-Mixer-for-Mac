# Volume Mixer for Mac

macOS üst menü çubuğundan (Menu Bar) her uygulamanın ses seviyesini ayrı ayrı kontrol etmeni sağlayan, Swift ve SwiftUI ile geliştirilmiş yerel (native) bir ses karıştırıcı uygulaması.

> **Özellik:** Dock'ta yer kaplamadan yalnızca menü çubuğundaki iPod ikonuyla çalışır (`LSUIElement = true`) ve modern macOS **CoreAudio Process Tap** mimarisine hazır şekilde tasarlanmıştır.

---

## Mimari Yapı

Proje, arayüzü ses motorundan bağımsız tutmak için **MVVM + Protocol-Oriented Dependency Injection** yaklaşımıyla katmanlara ayrılmıştır:

- `App/` — Uygulama yaşam döngüsü (`VolumeMixerApp`, `AppDelegate`) ve `MenuBarExtra` tanımı
- `Models/` — Değer tipli (Value Type) veri modelleri (`AudioApp`)
- `Protocols/` — Ses motoru arayüz sözleşmesi (`AudioEngineProtocol`)
- `Services/` — Ses motoru implementasyonları (`MockAudioEngine` ve ilerleyen fazlarda CoreAudio motoru)
- `ViewModels/` — `@Observable` durum yönetimi (`MixerViewModel`)
- `Views/` — Menü çubuğu açılır paneli, özel kaydırıcı (`VolumeSlider`) ve ayarlar ekranı

---

## Geliştirme Yol Haritası (Roadmap)

- [x] **Faz 0:** Proje iskeleti, `.app` paketleme betiği (`build_app.sh`) ve Git deposu
- [x] **Faz 1:** iPod menü çubuğu ikonu, açılır koyu cam panel UI, özel slider ve `MockAudioEngine`
- [ ] **Faz 2:** CoreAudio ile gerçek çalışan ses uygulamalarını keşfetme ve uygulama ikonlarını çekme
- [ ] **Faz 3:** `CATapDescription` + Ring Buffer ile uygulama bazlı canlı ses kısma / susturma
- [ ] **Faz 4:** Çıkış cihazı değişimi (AirPods/Hoparlör) ve `UserDefaults` ile kalıcı ses ayarları
- [ ] **Faz 5:** Mac açılışında otomatik başlatma (`SMAppService`) ve uygulama ikonu

---

## Derleme ve Çalıştırma

### Gereksinimler
- macOS 14.2+ (Apple Silicon / Intel)
- Xcode / Swift 6.0+

### Terminal'den `.app` Paketini Oluşturma ve Çalıştırma

```bash
./scripts/build_app.sh
open "build/Volume Mixer.app"
```

### Birim Testlerini Çalıştırma

```bash
swift test
```
