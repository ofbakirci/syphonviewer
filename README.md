# Syphon Viewer

Premiere Pro'nun program çıkışını (Mercury Transmit → Syphon Transmit) normal,
boyutlandırılabilir bir macOS penceresinde gösterir. Premiere 25.0'da kaldırılan
Reference Monitor'ün yerini tutar; Playback ayarlarındaki transmit çıkışının aksine
ekranı fullscreen işgal etmez ve istenen Space'e sabitlenebilir.

## İndir

İmzalı ve notarize edilmiş yapı: **[syphonviewer.nousworks.co](https://syphonviewer.nousworks.co)**

## Dosyalar

| Dosya | Ne işe yarar |
|---|---|
| `main.swift` | Tüm uygulama: Metal renderer + pencere + kaynak menüsü |
| `bridging.h` | Syphon framework'ün Obj-C API'sini Swift'e açar |
| `Info.plist` | App bundle metadata (`NSHighResolutionCapable` dahil) |
| `build.sh` | Derler, framework'ü gömer, `~/Applications/SyphonViewer.app` olarak kurar |

## Derleme

```bash
./build.sh
```

Ad-hoc imzayla `~/Applications/SyphonViewer.app` kurulur. Dağıtılacak yapı için:

```bash
SIGN_ID="Developer ID Application: Ad Soyad (TEAMID)" \
NOTARY_PROFILE=<notarytool-profili> ./build.sh
```

Bu mod hardened runtime ile imzalar, Apple'a notarize ettirir ve staple'lar.
Framework önce, bundle sonra imzalanır (`--deep` kullanılmaz).

Gereksinimler:

- Xcode Command Line Tools (`swiftc`)
- [Syphon Transmit](https://github.com/Syphon/Syphon-Transmit) plugin'i kurulu olmalı —
  `Syphon.framework` oradan alınıp app bundle'a kopyalanıyor:
  `/Library/Application Support/Adobe/Common/Plug-ins/7.0/MediaCore/Syphon Transmit.bundle`

## Kullanım

1. Premiere → Settings → Playback → **Syphon Transmit** işaretli olsun
   (monitör fullscreen tiki kapalı).
2. `SyphonViewer.app`'i aç. Kaynak varsa otomatik bağlanır.
3. **Kaynak** menüsünden sunucu değiştirilir.
4. **Pencere → Hep Üstte** (⌘T), **Tam Ekran** (⌘F).
5. Belirli bir Space'e sabitlemek: Dock ikonuna sağ tık → Options → Assign To This Desktop.

Pencere video oranında kilitlenir, konumunu ve boyutunu hatırlar.

## Teknik notlar

- **Retina:** `MTKView` + `autoResizeDrawable` ile drawable her zaman fiziksel piksel
  çözünürlüğünde. Simple Client'taki "köşede küçük görüntü" HiDPI bug'ı burada yapısal
  olarak oluşmuyor — "Open in Low Resolution" gerekmez.
- **Dikey çevirme:** Metal doku başlangıcı sol-üst, OpenGL'de sol-alt. Shader'daki UV
  tablosu buna göre ayarlı; ters görüntü olursa `main.swift` içindeki `uvs[4]` satırının
  V bileşenleri swap edilir.
- **Yük:** Syphon IOSurface paylaşımı — encode yok, kopya yok. Frame geldikçe çizilir
  (`isPaused = true` + `enableSetNeedsDisplay`), boşta CPU/GPU harcamaz.
- **Shader'lar** runtime'da derlenir; ayrı `.metallib` yok, tek kaynak dosya yeterli.
- **Thread:** Syphon'un sunucu duyuru bildirimleri arka plan kuyruğunda post edilir
  (framework bunu dokümante etmiyor). `serversChanged(_:)` bu yüzden işi ana thread'e
  aktarır — aksi halde menü güncellemesi AppKit assertion'ıyla çökerdi.

## Lisans

Uygulama kodu MIT ([LICENSE](LICENSE)). Bundle'a gömülen `Syphon.framework` ayrı bir
eser ve kendi lisansıyla gelir: Simplified BSD (Tom Butterworth & Anton Marini).
