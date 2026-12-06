<div align="center">

<img src="assets/caelestia.svg" width="80" alt="Caelestia logosu" />

# caelestia-kde

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-1793d1?logo=arch-linux&logoColor=white&style=for-the-badge&labelColor=101418)](https://archlinux.org)
[![Fedora](https://img.shields.io/badge/Fedora-51A2DA?logo=fedora&logoColor=white&style=for-the-badge&labelColor=101418)](https://fedoraproject.org)
[![Ubuntu](https://img.shields.io/badge/Ubuntu-E95420?logo=ubuntu&logoColor=white&style=for-the-badge&labelColor=101418)](https://ubuntu.com)
[![KDE Plasma](https://img.shields.io/badge/Plasma_6-1D99F3?logo=kde&logoColor=white&style=for-the-badge&labelColor=101418)](https://kde.org/plasma-desktop)
[![Lisans: GPL-3.0-or-later](https://img.shields.io/badge/License-GPL--3.0--or--later-9bd0cc?style=for-the-badge&labelColor=101418)](LICENSE)

</div>

> [!NOTE]
> Bu depo, [`caelestia-kde/caelestia`](https://github.com/caelestia-kde/caelestia) projesinin
> bir çatalıdır. Üst projeden farkları:
>
> - Döşeme için Krohnkite yerine Krohnkite çatalı olan
>   [Plasmyr](https://github.com/mmerchin/hyprkite) kullanılır.
> - Arayüz ve kurulum varsayılan olarak Türkçedir.
> - Görseller ve duvar kâğıtları figürsüzdür: varsayılan duvar kâğıtları,
>   [dharmx/walls](https://github.com/dharmx/walls) içinden insan ya da hayvan figürü
>   içermeyen 29 seçmedir ve listesi [`src/wallpapers/figursuz.txt`](src/wallpapers/figursuz.txt)
>   dosyasındadır.
>
> caelestia-kde, [`caelestia-dots/shell`](https://github.com/caelestia-dots/shell) kabuğunun
> KDE Plasma uyarlamasıdır. Özgün Hyprland yapılandırma dosyaları için
> [`caelestia-dots/caelestia`](https://github.com/caelestia-dots/caelestia) deposuna bakın.

> Bu çatalla ilgili sorularınızı lütfen ne resmî Caelestia Hyprland geliştiricilerine ne de
> üst projeye iletin; [bu çatalın GitHub sorunlarına](https://github.com/mmerchin/caelestia-kde/issues)
> yazın.

## Kurulum

**Gereksinimler:** Arch tabanlı, Fedora ya da Debian/Ubuntu - Wayland üzerinde KDE Plasma 6, Qt 6.9+

```bash
curl -fsSL https://raw.githubusercontent.com/mmerchin/caelestia-kde/main/install.sh | sh
```

### Güncelleme

- **Kurulum TUI'si:** kurulum programını çalıştırıp *Güncelle*'yi seçin
- **Grafik arayüz:** Nexus -> Güncellemeler -> dalı seçin -> Güncellemeleri Kur
- **Komut satırı:** `bash update.sh` komutunu çalıştırıp `main` (kararlı) ya da `dev` (en yeni) dalını seçin

Kabuk ayarları güncellemeler boyunca korunur.

### Kaldırma

*Ayarlar*'ı açın, *Hakkında* sayfasına gidin ve *Caelestia'yı Kaldır*'ı seçin. Bu, kaldırma
programını bir uçbirimde açar; program orada ayrıca onay ister.

Kurulum TUI'sinden *Kaldır*'ı da seçebilir ya da betiği doğrudan depo klonundan
çalıştırabilirsiniz:

```bash
bash ./uninstall.sh      # ya da: bash install.sh --uninstall
```

Paketten yapılan kurulumda çalıştırılacak bir betik yoktur: o satır bunun yerine paket
yöneticisinin komutunu gösterir.

## Kısayollar

| Kısayol | Eylem |
| --- | --- |
| `Meta` | Uygulama başlatıcı |
| `Meta + /` | Kısayol kopya kâğıdı |
| `Meta + X` | Duvar kâğıdı seçici |
| `Meta + Enter` | Uçbirim |
| `Meta + Tab` | Genel bakış |
| `Meta + 1-5` | Çalışma alanı değiştir |
| `Meta + B` | Bildirim kenar çubuğu |
| `Meta + V` | Pano geçmişi |
| `Meta + Shift + S` | Ekran görüntüsü |
| `Meta + Shift + A` | Google Lens |
| `Meta + Shift + D` | Metin tanıma |
| `Meta + Ctrl + S` | Ekran kaydedici |
| `Meta + Shift + C` | Renk seçici |
| `Meta + Shift + V` | Emoji seçici |

## Yapılandırma

Nexus'u açın (`Meta`, ardından `>Ayarlar`).

- Görünüm: duvar kâğıdı, renkler, yazı tipleri ve duvar kâğıdı slayt gösterisi
- Paneller: çubuğun her öğesi, gösterge paneli, başlatıcı, kenar çubuğu ve genel bakış
- Masaüstü: pencere kuralları, sağ tık menüsü, Plasmyr döşemesi
- Kısayollar: yerleşik her kısayolu yeniden atayın ya da komut kısayolu ekleyin
- Eklentiler: mağazaya göz atın ya da kendi derlediğiniz bir eklentiyi kurun

Duvar kâğıdını Görünüm'den ayarlayın. KDE'nin kendi duvar kâğıdı yöneticisi renk şemasını
yönetmez; onu kullanırsanız kabuk eski renklerde kalır.

Ayarlar `~/.config/caelestia/shell.json` dosyasına yazılır.

## Sorun giderme

| Sorun | Çözüm |
| --- | --- |
| Bileşenler görünmüyor | Oturumu kapatıp yeniden açın ya da `caelestia shell -d` çalıştırın |
| Renkler uygulanmıyor | `caelestia scheme set -n dynamic` ya da `caelestia wallpaper -f <görsel>` çalıştırın. Bkz. [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md#34-colors-not-applying) |
| Kurulum yarıda kaldı | `bash ./scripts/setup.sh` komutunu yeniden çalıştırın |
| Tam sıfırlama gerekiyor | Bkz. [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) |

Ayrıntılı günlükler için Nexus -> Hakkında -> Gelişmiş altından Hata Ayıklama Kipi'ni açın,
ardından `caelestia shell -l` çalıştırın. Hata bildirimleri ve sorular
[GitHub sorunlarına](https://github.com/mmerchin/caelestia-kde/issues) gider.

## Depo düzeni

```
installer/     TUI kurulum programı ve dağıtıma özel paket listeleri
  tui/         C++ TUI kaynağı ve CMakeLists dosyası
  data/        menu.json, theme.json, tui.version
  distro/      dağıtıma özel paket kurulumu (arch, debian, fedora)
scripts/       kurulum/güncelleme hattı: numaralı adımlar ve ortak lib/
src/           sisteme kopyalanan dosyalar ve gömülü alt modüller
shell/         QML kabuğu ve C++ QML eklentisi
docs/          kılavuzlar ve docs/architecture/ altındaki tasarım notları
tests/         adım betiği yardımcıları için bash testleri
tools/         depo bakım betikleri, hiçbir zaman dağıtılmaz
assets/        belgelerde kullanılan logo ve ekran görüntüleri
.github/       iş akışları, sorun ve PR şablonları, CI denetimleri
```

## Emeği geçenler

- [@soramanew](https://github.com/soramanew) tarafından geliştirilen [caelestia-dots/shell](https://github.com/caelestia-dots/shell) ve [Caelestia yapılandırma dosyaları](https://github.com/caelestia-dots/caelestia) - bu uyarlamanın üzerine kurulduğu tasarım dili, kabuk ve yapılandırma dosyaları
- [caelestia-kde/caelestia](https://github.com/caelestia-kde/caelestia) - bu çatalın dayandığı KDE uyarlaması
- [ladybug-me](https://github.com/ladybug-me) - KDE uyarlamasının öncüsü
- [0xSolanaceae](https://github.com/0xSolanaceae) - Baş bakımcı
- [Bali10050](https://github.com/Bali10050/Darkly) - Darkly Qt
- [wrymt](https://github.com/wrymt/darkly-gtk) - Darkly GTK
- [Haidir](https://bitbucket.org/dirn-typo/yet-another-monochrome-icon-set) - simge seti
- [liixini](https://github.com/liixini/skwd-wall) - skwd-wall
- [luisbocanegra](https://github.com/luisbocanegra/plasma-audio-visualizer) - plasma-audio-visualizer
- [dim-ghub](https://github.com/dim-ghub/caelestia-shell) - v2.0.0 özellikleri
- [dharmx](https://github.com/dharmx/walls) - varsayılan duvar kâğıtları
- [Krohnkite](https://codeberg.org/anametologin/Krohnkite) - Plasmyr'in dayandığı döşeme betiği

## Lisans

GPL-3.0-or-later - bkz. [LICENSE](LICENSE).
