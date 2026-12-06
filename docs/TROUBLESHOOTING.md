# Sorun Giderme

Bilinen hata durumları, nedenin nasıl doğrulanacağı ve sorunu gideren komut.

<a id="table-of-contents"></a>

## İçindekiler

1. [Derleme Sorunları](#1-build--compilation-issues)
2. [Bağımlılık ve Paket Sorunları](#2-dependency--package-issues)
3. [Çalışma Zamanı Sorunları — Kabuk](#3-runtime-issues--shell)
4. [Çalışma Zamanı Sorunları — Kilit Ekranı](#4-runtime-issues--lock-screen)
5. [Yapılandırma Sorunları](#5-configuration-issues)
6. [Ağ ve Vekil Sunucu Sorunları](#6-network--proxy-issues)
7. [KDE ve Plasma’ya Özgü Sorunlar](#7-kde--plasma-specific-issues)
   1. [Kurulum Programının Pencere Kuralları](#77-installer-window-rules)
   2. [Quick Share Dosya Alamıyor](#78-quick-share-cannot-receive-files)
   3. [Plasma Ses Görselleştiricisi](#79-plasma-audio-visualizer)
   4. [skwd-wall](#710-skwd-wall)
8. [Kurulum Sonrası Sorunlar](#8-post-install-issues)
9. [Kaldırma Sorunları](#9-uninstall-issues)
10. [Güncelleme Sorunları](#10-update-issues)
11. [Tanılama Komutları Başvurusu](#11-diagnostic-commands-reference)

<a id="1-build--compilation-issues"></a>

## 1. Derleme Sorunları

<a id="11-c-installer-compilation-fails"></a>

### 1.1 C++ Kurulum Programı Derlenemiyor

`setup.sh`, sürüm için önceden derlenmiş `caelestia-install` ikili dosyasını indirir ve doğrular. Mimariye ya da `tui.version` değerine uyan bir yapıt yoksa `installer/tui` dizinini derlemeye geri döner; bunun için **C++20** (`CMAKE_CXX_STANDARD 20`) ve derleme araç zinciri gerekir.

| Belirti | Olası Neden | Çözüm |
|---|---|---|
| `g++: command not found` | Derleme araçları kurulu değil | Arch: `sudo pacman -S base-devel` — Fedora: `sudo dnf install gcc-c++` |
| `cmake: command not found` | CMake eksik | `BASE_DISTRO` algılanırsa otomatik kurulum bunu halleder; aksi halde elle kurun |
| `[FATAL] Failed to build the Caelestia installer` | Genel CMake/make hatası | Derleme günlüğünü okuyun: `cat /tmp/caelestia_build.log` |
| Modern C++ özellikleriyle ilgili derleyici hatası | GCC sürümü 10’dan eski | GCC 10+ kurulu olduğundan emin olun: `g++ --version` |
| Çalışırken çıkış kodu 139 (SIGSEGV) | TUI’de bir C++ hatası | `/tmp/caelestia_installer_err.log` stderr günlüğüne bakın |
| Çalışırken çıkış kodu 127 | Eksik paylaşımlı kitaplık | Eksik `.so` dosyalarını bulmak için ikili dosyada `ldd` çalıştırın |

<a id="12-shell--plugin-compilation-fails"></a>

### 1.2 Kabuk / Eklenti Derlenemiyor

Kabuk derlemesi (`08-build-shell.sh`) **Qt 6.9+** ve birkaç sistem kitaplığı gerektirir. `shell/CMakeLists.txt` içindeki CMake projesi `qt_standard_project_setup(REQUIRES 6.9)` kullanır.

<a id="qt--qml-dependencies"></a>

#### Qt / QML Bağımlılıkları

| Eksik Bağımlılık | CMake Hatası İpucu | Arch Paketi | Fedora Paketi |
|---|---|---|---|
| Qt6::Qml / Qt6::Quick | `find_package` başarısız | `qt6-declarative` | `qt6-qtdeclarative-devel` |
| Qt6::ShaderTools | Shader aracı yapılandırması | `qt6-shadertools` | `qt6-qtshadertools-devel` |
| Qt6::WaylandClient | Wayland istemci eklentisi | `qt6-wayland` | `qt6-qtwayland-devel` |
| KF6WindowSystem | KWindowSystem bulunamadı | `kwindowsystem` | `kf6-kwindowsystem-devel` |
| KGlobalAccel | kglobalaccel bulunamadı | `kglobalaccel` | `kf6-kglobalaccel-devel` |
| KPipeWire | pipewire tümleştirmesi | `kpipewire` | `kf6-kpipewire-devel` |
| Protobuf | Quick Share: `find_package(Protobuf)` | `protobuf` | `protobuf-devel` |
| OpenSSL | Quick Share: `find_package(OpenSSL)` | `openssl` | `openssl-devel` |

<a id="library-dependencies-pkg_check_modules"></a>

#### Kitaplık Bağımlılıkları (pkg_check_modules)

| Kitaplık | Arch Paketi | Fedora Paketi |
|---|---|---|
| `libqalculate` | `libqalculate` | `libqalculate-devel` |
| `libpipewire-0.3` | `pipewire` | `pipewire-devel` |
| `aubio` | `aubio` | `aubio-devel` |
| `libcava` | Önceden derlenmiş sürüm dosyası / `libcava` | Önceden derlenmiş sürüm dosyası / `celestelove/libcava` (COPR) |
| `libpulse` | `libpulse` | `pulseaudio-libs-devel` |
| `libpam` | `pam` | `pam-devel` |
| `lm_sensors` (Fedora) | gerekmez | `lm_sensors-devel` |

**Fedora notu:** Özel `cmake/sensorslib.cmake` modülü `lm_sensors` kitaplığını yükler. Eksikse derleme, sensör desteğini sessizce atlayabilir.

<a id="13-missing-qml-module-metadata-after-build"></a>

### 1.3 Derlemeden Sonra "Missing QML Module Metadata"

```text
[ERR] Missing QML module metadata: $HOME/.local/lib/qt6/qml/Caelestia/Config/qmldir
```

Bu, CMake kurulum adımının gerekli `qmldir` ya da `.so` dosyalarını düzgün kopyalamadığı anlamına gelir.

**Nedenler ve çözümler:**
- **Kurulum öneki uyuşmazlığı:** Derleme `-DCMAKE_INSTALL_PREFIX=$HOME/.local` kullanır. Qt6 QML modüllerini başka bir yerde arıyorsa modül yüklenmez.
- **Eski derleme çıktıları:** Yeniden çalıştırmadan önce `rm -rf shell/build shell/plugin/build` komutunu çalıştırın
- **Yarım kalmış kurulum:** CMake kurulumu kesildiyse dosyalar eksik olabilir. `08-build-shell.sh` betiğini yeniden çalıştırın

<a id="14-ccache-not-speeding-up-rebuilds"></a>

### 1.4 ccache Yeniden Derlemeleri Hızlandırmıyor

Proje ccache’i hem `installer/CMakeLists.txt` hem de `shell/CMakeLists.txt` içinde etkinleştirir. Yeniden derlemeler hâlâ yavaşsa:

- ccache istatistiklerine bakın: `ccache -s`
- Önbellek dizini (`~/.cache/ccache`) çok küçük olabilir; büyütün: `ccache -M 5G`
- Hata ayıklama derlemeleri (`-DCMAKE_BUILD_TYPE=Debug`) çok daha yavaştır; kurulum programı `Release` kullanır

<a id="2-dependency--package-issues"></a>

## 2. Bağımlılık ve Paket Sorunları

<a id="21-arch-linux--yay-failures"></a>

### 2.1 Arch Linux / yay Hataları

| Sorun | Neden |
|---|---|
| `yay` kurulamıyor | Ağ sorunları, AUR’un çökmesi ya da PKGBUILD değişiklikleri. Betik (`installer/distro/arch/packages.sh`) paketleri tek tek yeniden dener ve `makepkg -si` yöntemine geri döner. |
| Kurulum sırasında `pacman` hataları | Betik önce `-Sy --noconfirm` (veritabanını yenileme), ardından `-S --needed --noconfirm` kullanır. Sistem güncelleme adımı (`00a-system-update.sh`) atlandıysa kısmi yükseltmeler çakışmalara yol açabilir. |

**Caelestia’nın kullandığı AUR paketleri:**

| AUR Paketi | Hata Belirtileri |
|---|---|
| `quickshell-git` | Kabuk başlamaz; otomatik başlatma 127 çıkış koduyla başarısız olur |
| `matugen` | `caelestia wallpaper` ve `caelestia scheme`, "matugen is not installed" hatasıyla başarısız olur. Arch’ın `extra` deposundadır, yani bir AUR paketi değildir; onsuz hiçbir şey temalanamadığı için burada listelenir. |
| `darkly` | KDE teması uygulanmaz |

<a id="22-fedora--copr-failures"></a>

### 2.2 Fedora / COPR Hataları

| Paket | COPR / Kaynak | Bilinen Sorunlar |
|---|---|---|
| `quickshell-git` | `errornointernet/quickshell` | COPR güncel olmayabilir |
| `gpu-screen-recorder` | `brycensranch/gpu-screen-recorder-git` | RPM Fusion’dan `ffmpeg` gerekebilir |
| `app2unit` | `celestelove/app2unit` | `make install` yöntemine geri döner |
| `libcava` | Önceden derlenmiş sürüm dosyası / `celestelove/libcava` | Önceden derlenmiş SDK’yı sürümden indirir; olmazsa COPR’a geri döner |
| `starship` | `atim/starship` | Kararlı, nadiren başarısız olur |
| `wl-clip-persist` | `leloubil/wl-clip-persist` | Pano içeriğinin kalıcı olması için gerekir |

**RPM Fusion gereksinimi:** H264 destekli `ffmpeg` için RPM Fusion gerekir. Betik bunu otomatik olarak etkinleştirir, ancak bu işlem bir vekil sunucunun arkasında ya da ağdan yalıtılmış sistemlerde başarısız olabilir.

**Fedora’da matugen:** `avengemedia/danklinux` COPR deposunda bulunur. Kurulum programı bu depoyu otomatik olarak etkinleştirir ve `matugen` paketini DNF ile kurar.

<a id="23-crlf--dos2unix-failure"></a>

### 2.3 CRLF / dos2unix Hatası

CRLF satır sonları algılanır ve `dos2unix` otomatik olarak kurulamazsa kurulum programı şu iletiyle **durur**:

```text
[FATAL] Line ending normalization step failed. Aborting installer.
```

**Çözüm:** `dos2unix` paketini elle kurun ya da normalleştirmeyi atlamak için CRLF sorusuna `n` yanıtını verin.

<a id="24-failed-packages-log"></a>

### 2.4 Başarısız Paketler Günlüğü

Kurulamayan paketler şu dosyaya kaydedilir:

```text
$XDG_CACHE_HOME/caelestia-kde/failed_packages.txt
```

Kurulum programı bir paket kurulamadığında **durmaz**; bunu günlüğe yazar ve devam eder. Kurulumdan sonra bir şey çalışmıyorsa bu dosyaya bakın.

<a id="3-runtime-issues--shell"></a>

## 3. Çalışma Zamanı Sorunları — Kabuk

<a id="31-shell-doesnt-start-after-login"></a>

### 3.1 Kabuk Oturum Açtıktan Sonra Başlamıyor

Kabuk, `caelestia install` komutunun bir kez etkinleştirdiği `caelestia-shell.service` systemd kullanıcı biriminden başlar. Kabuğun ihtiyaç duyduğu ortamı kaynaktan kurulumda `~/.local/bin/caelestia-autostart.sh`, paketle kurulumda ise `/usr/bin/caelestia-autostart` ayarlar; birim, hangi kuruluma aitse onu çalıştırır.

| Belirti | Olası Neden |
|---|---|
| Oturum açınca boş ekran | Kabuk ikili dosyası başladı ama hemen çöktü. `journalctl --user -xe` çıktısına bakın. |
| Plasma masaüstü görünüyor, kabuk yok | Birim başlamadı. `systemctl --user status caelestia-shell.service` ile, birimin etkin olup olmadığını görmek için de `systemctl --user is-enabled caelestia-shell.service` ile denetleyin. |
| Kabuk kısa bir süre görünüp kayboluyor | Quickshell çöktü. Bir uçbirimden elle çalıştırın. |
| `quickshell: command not found` | Oturum açılırken Quickshell PATH’te değil. Birimin çalıştırdığı sarmalayıcı ikili dosyanın yolunu çözer. |

**Hata ayıklamak için elle başlatma:**
```bash
export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml"
export CAELESTIA_LIB_DIR="$HOME/.local/lib/caelestia"
quickshell -d -n -p ~/.config/quickshell/caelestia/shell.qml
```

<a id="32-environment-variables-not-set-on-login"></a>

### 3.2 Oturum Açılırken Ortam Değişkenleri Ayarlanmıyor

Değişkenler iki yerde bulunur:
1. `~/.config/environment.d/caelestia.conf`: systemd bunu her oturum süreci ve kabuğun biriminin altında çalıştığı kullanıcı yöneticisi için okur.
2. `~/.config/plasma-workspace/env/caelestia.sh`: KDE Plasma bunu oturum başlarken KWin, `kscreenlocker_greet` ve grafik uygulamalar için yükler.

```bash
QML2_IMPORT_PATH=$HOME/.local/lib/qt6/qml:$HOME/.config/quickshell/caelestia
CAELESTIA_LIB_DIR=$HOME/.local/lib/caelestia
CAELESTIA_BIN_DIR=$HOME/.local/bin
CAELESTIA_SHELL_CONFIG=$HOME/.config/quickshell/caelestia/shell.qml
```

**Eksiklerse:** `scripts/08-build-shell.sh` betiğini yeniden çalıştırın, ardından oturumu kapatıp
yeniden açın. systemd kullanıcı yöneticisinde ne olduğunu `systemctl --user show-environment` listeler.

<a id="33-window-thumbnails--screencast-not-working"></a>

### 3.3 Pencere Küçük Resimleri / Ekran Yayını Çalışmıyor

KWin, `zkde_screencast_unstable_v1` protokolünü yalnızca `.desktop` dosyasında bu protokolü listeleyen istemcilere verir.

**Çözüm:**
```bash
# Verify the desktop file exists
cat ~/.local/share/applications/quickshell.desktop
# Rebuild KService cache
kbuildsycoca6 --noincremental
# Reload KWin
qdbus6 org.kde.KWin /KWin reconfigure
```

Desktop dosyası eksikse `scripts/10-autostart.sh` betiğini yeniden çalıştırın.

<a id="331-screen-sharing--camera-freezes-vesktop-or-other-apps"></a>

### 3.3.1 Ekran Paylaşımı / Kamera Vesktop’u (ya da Başka Uygulamaları) Donduruyor

Bazı NVIDIA + KWin kurulumları, KWin’in ayrıcalıklı `zkde_screencast_unstable_v1`
protokolünü aynı anda kullanan iki ayrı istemciyi kaldıramaz. Caelestia bu
protokolü görev çubuğu, genel bakış ve alt-tab için canlı pencere küçük resimlerinde
kullanır; bu da aynı KWin alt sistemini xdg-desktop-portal-kde üzerinden kullanan
başka bir uygulamanın ekran yayınıyla (örneğin sesli Vesktop ekran paylaşımı ya da
kamera) çakışıp o uygulamanın donmasına veya çökmesine yol açabilir.

**Çözüm:** Canlı pencere önizlemelerini kapatın:
- Nexus -> Görev çubuğu -> "Canlı pencere önizlemeleri" anahtarı ya da
- `shell.json` içinde `"bar": { "livePreviews": false }` ayarlayıp yeniden yükleyin

Bu durumda küçük resimler canlı video yerine durağan uygulama simgelerine döner ve
Caelestia bu protokolü hiç kullanmaz.

<a id="332-black-window-in-screen-center-xwaylandvideobridge-1006"></a>

### 3.3.2 Ekranın Ortasında Siyah Pencere (xwaylandvideobridge) ([#1006](https://github.com/caelestia-kde/caelestia/issues/1006))

`xwaylandvideobridge` uygulamasının otomatik başladığı sistemlerde (Fedora KDE gibi), açılışta ekranın ortasında opak, siyah, yüzen bir pencere belirebilir ve masaüstüne her tıklandığında yeniden görünebilir.

**Neden:**
`xwaylandvideobridge`, boşta duran sahte bir X11 yardımcı penceresi (`ContentsWindow`, `setOpacity(0)` ile `Qt::black` boyanmış) oluşturur. Bazı derlemelerde (ör. Fedora) bu pencere iletişim kutusu (`types 32`) olarak işaretlenir. Caelestia’nın `caelestia-dialogs` kuralı tüm iletişim kutularını ortaladığı (`placement 5`) ve `caelestia-opacity` kuralı `types 33` (`Normal | Dialog`) için etkin olmayan pencere opaklığını %95’e zorladığı için KWin bu köprü yardımcı penceresini ortalıyor ve Quickshell’in alt katmanının üstünde %95 opaklıkla çiziyordu. Odaklandığında pencere kendi %0 etkin opaklığına dönüyor (kayboluyor), ama odak masaüstüne geçer geçmez yeniden %95 opaklığa dönüyordu.

KWin kuralları yukarıdan aşağıya değerlendirdiği ve öznitelik çakışmalarını **ilk eşleşen kazanır** ilkesiyle çözdüğü için, genel kuralların özel kuralları ezmemesi adına özel uygulama kurallarının `[General] rules=` listesinde genel kapsayıcı kurallardan önce gelmesi gerekir.

**Çözüm:**
`caelestia-xwaylandvideobridge` kuralını `~/.config/kwinrulesrc` dosyasında genel kuralların önüne yazmak için Caelestia pencere kurallarını yeniden uygulayın:

```bash
bash scripts/04a-window-rules.sh
```

Kural alt dize eşleşmesi (`wmclassmatch 2`) kullanır, `types` değerini belirtmez (hem Dialog hem Normal pencere türleriyle eşleşir), ortalamayı önlemek için `placement 0` (NoPlacement) uygular, etkin ve etkin olmayan opaklığı %0’a zorlar ve pencereyi görev çubuklarını, sayfalayıcıları ve pencere değiştiricileri atlayarak diğerlerinin altında kalacak şekilde işaretler.

<a id="333-shell-crash-loops-when-mangohud-is-enabled-session-wide-940"></a>

### 3.3.3 MangoHud Tüm Oturumda Etkinken Kabuk Sürekli Çöküp Yeniden Başlıyor ([#940](https://github.com/caelestia-kde/caelestia/issues/940))

`MANGOHUD=1` tüm oturum için ayarlandığında (oyun dağıtımlarında yaygındır, ör.
`~/.config/environment.d/` içinde), kabuk başladıktan birkaç saniye sonra ölür ve
`caelestia-shell.service` onu döngü halinde yeniden başlatır; "Yenilikler" penceresi her
seferinde yeniden belirir ve kısayollar çalışmaz hale gelir.

**Neden:**
MangoHud, yükleyicinin oturumdaki *her* sürece eklediği örtük bir Vulkan katmanı kurar.
QtMultimedia’nın FFmpeg arka ucu, bir `MediaPlayer` oluşur oluşmaz donanımsal kod çözme için
bir Vulkan aygıtı oluşturur ve MangoHud `vkCreateDevice` içinde çöker. Geri izleme
`libMangoHud.so` ← `vkCreateDevice` ← `libavutil` ← `libffmpegmediaplugin.so` ile biter ve
aynı çökme kabuk dışında da `MANGOHUD=1 qml6 player.qml` ile yaşanır.

**Çözüm:**
Kabuğun birimi `Environment=DISABLE_MANGOHUD=1` ile MangoHud’u devre dışı bırakır; böylece
oyunlar kaplamalarını korurken katman hiçbir zaman kabuğa yüklenmez. Bu değişiklikten beri
böyle gelir; mevcut bir kurulum bunu şu komutu yeniden çalıştırarak alır:

```bash
bash scripts/10-autostart.sh
```

Daha eski bir kurulumda, kabuğa dokunmadan aynı şey:

```ini
# ~/.config/systemd/user/caelestia-shell.service.d/no-mangohud.conf
[Service]
Environment=DISABLE_MANGOHUD=1
```

**Doğrulama:**
```bash
systemctl --user show -p NRestarts --value caelestia-shell.service   # stays at 0
journalctl --user -u caelestia-shell.service | grep -c core-dump     # no new entries
```

<a id="34-colors-not-applying"></a>

### 3.4 Renkler Uygulanmıyor

| Belirti | Çözüm |
|---|---|
| Renkler duvar kâğıdıyla değişmiyor | `caelestia wallpaper -f <görsel>` paleti üretir ve uygular. Plasma eski palette kalıyorsa `plasma-apply-colorscheme --list-schemes` çıktısında `Matugen` adının geçtiğini denetleyin. |
| Sistem Ayarları’nda iki Material You girdisi var | Beklenen durum: `Matugen` ve `Matugen Alt`. `plasma-apply-colorscheme`, zaten etkin olan şema verildiğinde hiçbir şey yapmaz; bu yüzden palet, ikisinden o an etkin olmayanın adıyla uygulanır. |
| Kalıntı bir vurgu rengi paleti bastırıyor | Plasma odak, bağlantı ve seçim renklerini `kdeglobals` içindeki vurgu renginden yeniden yazar; bu yüzden palet bu anahtar kaldırılarak uygulanır. Anahtar yeniden ayarlanırsa (Sistem Ayarları ya da kendi tema aracınız) onun yönettiği renkler onu izler. |
| Renkler yerleşik varsayılana (Mocha) dönüyor | Komut satırı aracı dinamik renkleri en son bildirilen duvar kâğıdından türetir. Hiç duvar kâğıdı bilmiyorsa hiçbir şey yazmaz ve kabuk kendi varsayılan paletinde kalır. Kabuk her başlangıçta gösterdiği duvar kâğıdından paleti yeniden türetir. |
| Konsole kendi renklerinde kalıyor | Komut `~/.local/share/konsole/Matugen.colorscheme` dosyasını yazar ve var olan profilleri ona yönlendirir. Konsole’un yerleşik varsayılan profili bir dosya değildir, bu yüzden yeni bir hesapta yönlendirilecek bir şey yoktur: bir kez profil oluşturun, bir sonraki değişiklik onu temalar. |
| Masaüstü iki palet arasında titriyor | Eski bir kurulumdan kalan `kde-material-you-colors` birimi hâlâ kendi şemasını uyguluyor. Bkz. 3.7. |

Yeniden başlatılacak bir hizmet yoktur. Paleti kabuğun çağırdığı komut üretir ve uygular; bu yüzden
elle yeniden yapmanın yolu şudur:

```bash
caelestia scheme set -n dynamic      # re-derive from the wallpaper on screen
caelestia wallpaper -f ~/Pictures/Wallpapers/one.png
```

<a id="35-screen-recording-issues"></a>

### 3.5 Ekran Kaydı Sorunları

| Belirti | Neden |
|---|---|
| Kayıt takılmış görünüyor | `gpu-screen-recorder` kurulu değil ya da PATH’te değil |
| Portal iletişim kutusu çıkmıyor | `caelestia-record` sarmalayıcısı `gpu-screen-recorder` başlamadan önce `plasma-xdg-desktop-portal-kde` ve `xdg-desktop-portal` hizmetlerini yeniden başlatır. Portal yine de çıkmıyorsa bunları elle yeniden başlatın: `systemctl --user restart plasma-xdg-desktop-portal-kde xdg-desktop-portal`. |
| Kayıt başlamıyor | `caelestia-record`, `gpu-screen-recorder` aracını KDE’ye özgü ekran algılama (`kscreen-doctor` ile) ve portal yönetimiyle doğrudan sarar. Python/OpenCV bağımlılığı yoktur. |

Kaydedici artık hem `pidof gpu-screen-recorder` sonucunu hem de `recording.mp4` dosyasının var olduğunu doğrular; böylece eski PID eşleşmelerinden kaynaklanan yanlış pozitifler önlenir.

<a id="36-screenshot-issues"></a>

### 3.6 Ekran Görüntüsü Sorunları

Ekran görüntüsü aracı, `caelestia-screenshot` sarmalayıcısı üzerinden `spectacle` (KDE’nin yerel ekran görüntüsü aracı) kullanır.

- `spectacle` kurulu değilse ekran görüntüleri sessizce başarısız olur
- Tam ekran görüntüleri varsayılan olarak `~/Pictures/Screenshots/` dizinine kaydedilir

<a id="37-screen-flashes-and-the-shell-stutters-every-second"></a>

### 3.7 Ekran Yanıp Sönüyor ve Kabuk Her Saniye Takılıyor

Ekran yanıp söner, renkler kısa süreliğine yanlış görünür ve kabuk yaklaşık bir saniye
donar; bu, kabaca saniyede bir tekrarlanır.

Bunun nedeni takılıp kalan `kde-material-you-colors` idi. Her döngüde paletin
değiştiğine karar veriyor, aynı şemayı yeniden uyguluyor ve her seferinde
`plasma-apply-colorscheme` başlatıyordu; her uygulama da `kdeglobals` dosyasını yeniden
yazıp tüm pencereleri yeniden çizdiriyordu. Artık hiçbir bileşen onu çalıştırmaz: kurulmaz,
kurulum programı birimini kaldırır ve palet her yoklamada bir değil, her değişiklikte bir kez
uygulanır.

Hâlâ oluyorsa arkasında eski bir kurulumdan kalan bir birim vardır:

```bash
systemctl --user status kde-material-you-colors   # active means it is still applying
systemctl --user disable --now kde-material-you-colors
pgrep -af plasma-apply-colorscheme                # a new pid every second means something still loops
```

Elle uğraşmak istemezseniz `bash scripts/10-autostart.sh` bu birimi durdurup siler.
Ayrıca KMY’nin Sistem Ayarları’nda bıraktığı `MaterialYou*.colors` dosyalarını da
kaldırır.

Duvar kâğıdı ya da tema değiştiğinde paletin bir kez uygulanması beklenen bir durumdur
ve bunların hiçbirini tetiklemez.

<a id="38-workspace-tracker-effect-stops-loading-after-a-kde-update"></a>

### 3.8 Çalışma Alanı İzleyici Efekti Bir KDE Güncellemesinden Sonra Yüklenmiyor

Çalışma alanı hapları her ekranda odaklı ekranın masaüstünü gösterir, kaydırma hareketi
izlenmez ve kabuk, çalışma alanı izleyici efektinin çalışmadığını bildirir.

`kwin_workspace_tracker` derlenmiş bir KWin efektidir ve KWin, ikili bir efektin sürümler
arasında çalışmaya devam edeceğine dair hiçbir söz vermez: efekt libkwin’in iç yapılarına
bağlanır ve KDE bunları güncellediğinde yeniden bağlanması gerekir. KWin bu durumda eski
ikili dosyayı reddeder; ekran başına masaüstleri ve kaydırma uzaklığı artık gelmez. Bunun
için sıradan bir `pacman -Syu` yeterlidir; Caelestia’da bozulan bir şey yoktur.

Kurulum programını ya da `update.sh` betiğini yeniden çalıştırarak yeniden derleyin, ardından
oturumu kapatıp yeniden açın; KWin efektleri yalnızca başlangıçta yükler:

```bash
bash update.sh                     # rebuilds and reinstalls the effect
qdbus6 org.kde.KWin /Caelestia/Workspaces org.freedesktop.DBus.Introspectable.Introspect
```

Son komut, efekt yeniden yüklendiğinde efektin arayüzünü yazdırır, yüklenmemişken
başarısız olur. `bash shell/scripts/check-workspace-tracker.sh` aynı soruyu bir çıkış
koduyla yanıtlar (3, etkin ama yüklenmemiş demektir).

Kabuk oturum açılırken aynı şeyi denetler, ama *Masaüstü izleme kapalı* bildirimini
belirli bir hatayı yalnızca ilk gördüğünde gösterir. Sonrasında neden bildirim yerine
günlüğe (`journalctl --user -u caelestia-shell | grep WorkspaceTrackerGuard`) yazılır;
aksi halde aynı uyuşmazlık, efekt yeniden derlenene kadar her oturum açılışında panelleri
kaplardı. Efekti yeniden derleyip yeniden oturum açmak kaydı siler; böylece daha sonraki
bir bozulma yeniden duyurulur.

<a id="39-copypaste-crashes-krita-or-inkscape-cliphistservice"></a>

### 3.9 Kopyala/Yapıştır Krita’yı ya da Inkscape’i Çökertiyor (cliphist.service)

Krita, belge içinde bir seçim kopyalanıp yapıştırıldığında çöker; başka bir uygulamadan
kopyalanan bir görseli yapıştırmak ise çalışır. Inkscape her şeyin kopyalanıp
yapıştırılmasında çöker. Pano hizmetini durdurmak çökmeleri durdurur:

```bash
systemctl --user stop cliphist.service   # the crash should go away with it
systemctl --user start cliphist.service
pgrep -a wl-clip-persist                 # confirms the helper below is running
```

Birim üç yardımcı çalıştırır: iki `wl-paste --watch cliphist store` izleyicisi ve
`wl-clip-persist`. İzleyiciler panoyu yalnızca okur, bu yüzden onu bozamazlar.
`wl-clip-persist` ise bozar: yeni bir seçimin **her** MIME türünü belleğe okur ve ardından
panoyu kendisi yeniden sunar; böylece kopyalayan uygulama artık seçimin sahibi olmaz.

Panoya sürece özel bir veri koyan uygulamalar, bu veriyi kendi pano nesnelerinden geri
okumayı bekler. Krita ham `KisNode*` işaretçilerini
`application/x-krita-node-internal-pointer` biçiminde dizgeleştirir ve içindeki pid kendi
pid’i olduğu sürece yapıştırmada bu veriyi doğrudan `dynamic_cast` işlemine verir
(`KisMimeData::tryLoadInternalNodes`); Inkscape de `image/x-inkscape-svg` için aynısını
yapar. `wl-clip-persist` veriyi yeniden sunduğunda işaretçiler geçersiz kalır ve yapıştırma
`__dynamic_cast` içinde çöker.

Bu yüzden birim `wl-clip-persist` aracına `--all-mime-type-regex` geçirir; bu da aracın, bu
özel biçimlerden birini sunan her seçim olayını rahat bırakmasını sağlar. `wl-clip-persist`
bir olayı yalnızca sunduğu **her** MIME türü süzgeçle eşleşiyorsa işler; bu yüzden hem özel bir
biçim hem de örneğin `text/plain` taşıyan bir seçim tümüyle atlanır: izleyiciler onu yine pano
geçmişine ekler, ama artık kopyalandığı uygulamadan sonra yaşamaz. Yalnızca genel biçimler
sunan seçimler eskisi gibi kalıcıdır; kurulum bu listeyi, onu okuyan bayrağın yanında
`~/.local/bin/caelestia-cliphist` içinde tutar.

Düzeltmeden eski bir kurulumda ya da kendi pano düzeninizi kullanıyorsanız aynı bayrağı
kendiniz geçirin:

```bash
wl-clip-persist --clipboard regular \
    --all-mime-type-regex '(?i)^(?!(?:application/x-krita-|image/x-inkscape-svg)).+'
```

Hizmet çalışırken kendi içeriğini yapıştırınca çöken başka bir uygulama da aynı sınıfa
girer: biçiminin süzgece eklenebilmesi için bunu
[sorun kaydı olarak bildirin](https://github.com/mmerchin/caelestia-kde/issues).

<a id="310-launcher-search-mode-finds-nothing"></a>

### 3.10 Başlatıcının Arama Kipi Hiçbir Şey Bulmuyor

Başlatıcının sistem genelindeki araması (`>search <sorgu>`), dosyalara, konumlara, web
kısayollarına, sözlüğe, birim ve döviz dönüştürmeye ve ayar modüllerine ulaşan KDE’nin
KRunner bileşeniyle çalışır. KRunner’ın D-Bus hizmeti yalnızca arayüz denetim yöntemlerini
sunar; bu yüzden kabuk doğrudan kitaplıkla konuşur ve köprü yalnızca geliştirme paketi
varken derlenir:

```bash
pacman -Q kf6-krunner          # Arch: the runtime is usually already there
pacman -S kf6-krunner          # headers + CMake config the bridge needs
dnf install kf6-krunner-devel  # Fedora
apt install libkf6runner-dev   # Debian and Ubuntu
```

*Dosyalar* sonuçlarının arkasındaki dizinleyici ayrı bir pakettir (Arch’ta `baloo`,
Fedora’da `kf6-baloo`, Debian’da `baloo6`); kurulum programları ikisini de kurar.

`>calc` çalışırken `>search` hiçbir şey göstermiyorsa kabuk bu özellik olmadan
derlenmiştir. Kurulu eklentinin neyle derlendiğine bakın:

```bash
ldd ~/.local/lib/qt6/qml/Caelestia/lib/libcaelestia-services.so | grep -i runner
```

`libKF6Runner` satırı yoksa eklenti KRunner desteğinden öncedir ya da başlık dosyaları
olmayan bir makinede derlenmiştir; paketi kurduktan sonra kabuğu yeniden kurun. KRunner ile
yapılan bir derlemede başlatıcının eylem listesinde `search` bulunur; KRunner olmadan
`KRunnerBridge.available` değeri `false` olur ve kip hata vermek yerine yalnızca sonuç
göstermez.

Köprü yerindeyken sonuçların boş gelmesi genellikle ilgili çalıştırıcının etkin olmadığı
anlamına gelir. İlgili olanı *Sistem Ayarları → Arama → Plasma Araması* içinden açın
(özellikle Baloo için *Dosyalar*) ve dosya dizininin var olduğunu denetleyin:

```bash
balooctl6 status                # "indexing" or "idle" is healthy
```

*Search DuckDuckGo for …* diyen sonuçlar web aramalarıdır: KRunner’ın *Web Arama Anahtar
Sözcükleri* çalıştırıcısı başka hiçbir şey eşleşmediğinde yapılandırılmış motoru önerir;
KRunner önermediğinde arama kipi aynı satırı kendisi ekler. Motor KDE’nin seçimidir ve
`~/.config/kuriikwsfilterrc` içinde `DefaultWebShortcut` olarak saklanır; bu dosya yoksa
yerleşik varsayılan olan DuckDuckGo geçerlidir. Sağlayıcılar `kio` ile birlikte
`/usr/share/kf6/searchproviders/*.desktop` olarak gelir ve değer, `Keys=` satırındaki
takma adlardan biri değil, sağlayıcının *dosya adıdır* (`google`, `duckduckgo`, …). Bu takma
adlar yalnızca yazdığınız şeye uygulanır; yani `ddg:cats`, yapılandırılmış motor hangisi
olursa olsun doğrudan DuckDuckGo’da arar.

Motoru *Nexus → Uygulamalar → Web arama motoru* içinden, KDE’nin *Sistem Ayarları → Arama →
Web Arama Anahtar Sözcükleri* sayfasından (`kcmshell6 kcm_webshortcuts`) seçin ya da bir kez
ayarlayın:

```bash
kwriteconfig6 --file kuriikwsfilterrc --group General --key DefaultWebShortcut google
```

Baloo’nun dizini oluşana kadar bir dosya adı için tek eşleşme çoğu zaman web satırıdır; bu da
bir geri dönüş seçeneğini hata gibi gösterir.

<a id="311-the-calendar-agenda-stays-empty"></a>

### 3.11 Takvim Ajandası Boş Kalıyor

Ajanda iCalendar (`.ics`) kaynaklarını okur; kabuğun kendine ait bir PIM yığını yoktur.
Ajanda saat açılır penceresinde bulunur; saatin üzerine gelin ya da tıklayın. Ay ızgarası
etkinliği olan günleri işaretler, altındaki liste ise seçtiğiniz günü gösterir: bir günün
etkinliklerini saat ve konumlarıyla görmek için o güne tıklayın. Açılır pencere
*Henüz takvim yok* diyorsa hiçbir şey yapılandırılmamıştır: o satıra tıklayın ya da
*Nexus → Hizmetler → Takvimler ve ajanda* sayfasına gidin. Google Takvim için adres
**Ayarlar → takvim → "iCal biçiminde gizli adres"** yolundadır; Nextcloud, Fastmail ve
KOrganizer da benzer bir dışa aktarma bağlantısı verir, yerel bir `.ics` yolu da çalışır.

Açılır pencere hiç görünmüyorsa *Nexus → Paneller → Saat* içindeki *Takvim açılır penceresi*
anahtarı kapalıdır; varsayılan olarak açıktır, ama bu varsayılandan önce yazılmış bir
`shell.json` hâlâ `bar.popouts.clock: false` içerebilir.

Kaynaklar yapılandırılmış ama hiçbir etkinlik görünmüyorsa:

```bash
# What the shell runs, and what it gets back
python3 ~/.config/quickshell/caelestia/scripts/calendar_events.py \
  --days 14 --source 'Work=https://calendar.google.com/…/basic.ics'
```

* `No time zone found with key …`, sistemin saat dilimi veritabanının eksik olduğu anlamına
  gelir; `tzdata` paketini kurun.
* Bir `[[errors]]` girdisi başarısız olan kaynağı adlandırır; diğerleri yine yüklenir, yani
  tek bir bozuk bağlantı ajandayı boşaltamaz.
* Yinelenen etkinlikler burada açılır ve yalnızca `DAILY`, `WEEKLY`, `MONTHLY` ve `YEARLY`
  kuralları anlaşılır. Sıra dışı `BY*` birleşimlerine dayanan bir takvim, her istisnayı değil,
  ana etkinliği ve onun düz yinelemelerini gösterir.
* Getirilen adresler `~/.cache/caelestia/calendar` altında beş dakika önbelleğe alınır ve
  önbellek yeniden indirilmek yerine takvimin `ETag` değeriyle doğrulanır. Ajanda her beş
  dakikada bir ve açılır pencere her açıldığında kendiliğinden yeniden okur; böylece Google’da
  yapılan bir düzenleme birkaç dakika içinde görünür. Nexus’taki *Yenile* yeniden getirmeyi zorlar.
* Google’ın verdiği adres **salt okunurdur**: kabuk takvimi gösterebilir ama ona yazamaz.
  Düzenleme Google Takvim’de ya da zaten kullandığınız istemcide yapılır.

<a id="312-focus-sessions-turn-notifications-off-at-the-wrong-time"></a>

### 3.12 Odak Oturumları Bildirimleri Yanlış Zamanda Kapatıyor

Odak oturumu, kabuğun Rahatsız Etmeyin kipini kendiliğinden açtığı bir zaman aralığıdır
(günler artı başlangıç ve bitiş). Bitişi başlangıcından önce olan bir aralık gece boyunca
sürer ve başladığı güne aittir; pazartesi için `22:00–07:00` salı sabahını kapsar.

* Rahatsız Etmeyin kapanmıyorsa bir oturumun hâlâ sürüp sürmediğine bakın:
  *Nexus → Bildirimler → Odak oturumları* aralığı ve bitiş saatini gösterir.
* Bir oturum sırasında Rahatsız Etmeyin’i elle kapatmak, aralık bitene kadar onu kapalı tutar;
  kabuk yalnızca kendi açtığı Rahatsız Etmeyin’i kapatır.
* Size yine de ulaşması gereken bir uygulama *İzin verilenler* listesine eklenir; ad,
  bildirimin taşıdığı uygulama adıyla eşleşmelidir; bu da `notify-send -a <ad>` ve çoğu
  mesajlaşma uygulamasının ayarladığı addır.

<a id="3121-an-applications-notifications-stopped-arriving"></a>

### 3.12.1 Bir Uygulamanın Bildirimleri Gelmez Oldu

Bir uygulamayı iki ayrı uygulama listesi susturabilir ve bunlar farklı sorulara yanıt verir.
*Nexus → Ses → Sessize alınan bildirim uygulamaları* ikisini de gösterir:

* **Bildirimleri kapalı**: hiçbir şey gelmez; afiş yok, ses yok, bildirim listesine hiçbir şey
  eklenmez ve hiçbir şey okunmamış sayılmaz. Bir bildirimdeki üstü çizili zil düğmesi bunu yapar;
  böylece bir uygulama ayarları açmadan doğrudan bildiriminden kapatılabilir.
* **Sessiz bildirimler**: bildirim yine gelir ve listelenir; yalnızca uyarı sesi atlanır.

İlk liste bildirim yapılandırmasındaki `mutedApps`, ikincisi `audio.sounds.disabledNotifApps`
değeridir; bir uygulama ikisinde birden olabilir ve daha güçlü olan geçerli olur. İkisi de,
bitiş zamanı olan oturum genelindeki bir anahtar olan Rahatsız Etmeyin ile ya da Rahatsız
Etmeyin açıkken kimin geçebileceğine karar veren odak izin listesiyle aynı şey değildir:

```bash
caelestia shell notifs mutedApps                   # the apps that send nothing, as JSON
caelestia shell notifs mute firefox                # turn one off
caelestia shell notifs unmute firefox              # and back on
caelestia shell notifs search invoice              # what the search box would show
```

Kenar çubuğundaki liste aranabilir: "Bildirimler" yanındaki büyüteç, geçmişi (yeniden
başlatmalar arasında saklanır, en çok *Nexus → Bildirimler → Saklanan en fazla bildirim* kadar)
uygulama adına, özete ve gövde metnine göre daraltır.

<a id="313-shell-text-does-not-follow-the-system-text-size"></a>

### 3.13 Kabuk Metni Sistem Metin Boyutunu İzlemiyor

Kabuk kendi yazı tipi belirteçleriyle çizer; bu yüzden *Nexus → Erişilebilirlik → Sistem
metin boyutunu izle* açık olmadıkça (varsayılan olarak açıktır) KDE’nin yazı tipi boyutu ona
ulaşmaz. Bu ayar açıkken kabuk `~/.config/kdeglobals` içinden `[General] font` değerini
okur ve punto boyutunu 10 pt tabana göre ölçek olarak kullanır:

```bash
kreadconfig6 --file kdeglobals --group General --key font   # e.g. "Noto Sans,11,-1,5,…"
```

Anahtarın olmaması KDE’nin varsayılanında, yani 10 pt tabanda çalıştığı anlamına gelir; bu
yüzden kabuk %100’de kalır. Yalnızca kabukta farklı bir boyut isteniyorsa anahtarı kapatıp
bunun yerine *Yazı tipi ölçeği* ayarını kullanın.

<a id="314-magnifier-colour-filters-or-screen-reader-do-nothing"></a>

### 3.14 Büyüteç, Renk Süzgeçleri ya da Ekran Okuyucu Hiçbir Şey Yapmıyor

Bunlar kabuk özellikleri değildir: büyüteç, renk tersine çevirme ve renk körlüğü düzeltmesi
**KWin efektleridir**; kabuk yalnızca onları yükleyip kaldırabilir, kısayollar ve süzgeç
seçimi ise *Sistem Ayarları → Erişilebilirlik* içindedir. KWin’in ne bildirdiğine bakın:

```bash
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded zoom
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.listOfEffects | tr ',' '\n' | grep -i colour
```

Ekran okuyucu Orca’dır ve kurulu olması gerekir (Arch’ta `orca`, diğerlerinde `gnome-orca`).
Sayfa, çalışamayacak bir düğme sunmak yerine onu eksik olarak bildirir.

<a id="315-displays-page-is-empty-or-changes-do-not-stick"></a>

### 3.15 Ekranlar Sayfası Boş ya da Değişiklikler Kalıcı Olmuyor

Nexus ekran düzenini Sistem Ayarları’nın kullandığı bileşen olan **KScreen** üzerinden okur ve
yazar; bu yüzden gösterdiği şey gerçek düzendir ve her değişikliği kabuk değil KScreen uygular:

```bash
kscreen-doctor -j | head -20        # what the page reads
kscreen-doctor output.eDP-1.scale.1.5   # what the page runs for a change
```

Sayfa "kscreen-doctor yok" notunu gösteriyorsa paket eksiktir (Arch’ta `kscreen`, diğerlerinde
`kscreen5`/`libkscreen`). Bir süre sonra geri alınan bir değişiklik, KScreen’in onu reddettiği
anlamına gelir; örneğin etkin tek çıkışı kapatmak; etkinleştirme anahtarı bunu bilerek reddeder.
Döndürmeyi KScreen bir bit bayrağı olarak bildirir (1 yok, 2 sol, 4 baş aşağı, 8 sağ); bu yüzden
sayfa onu göstermeden önce adlandırır.

Giriş aygıtları (işaretçi, dokunmatik yüzey, klavye) burada bilerek yinelenmez: bu ayarları
Plasma’nın KCM’leri uygular; bu yüzden sayfa, zamanla ayrışacak ikinci bir kopya tutmak yerine
onları açar.

<a id="316-a-startup-program-does-not-run"></a>

### 3.16 Bir Başlangıç Programı Çalışmıyor

Oturum açılışı programları XDG otomatik başlatma desktop dosyalarıdır. Kabuk `~/.config/autostart`
dizinini ve her `XDG_CONFIG_DIRS` dizinini (genellikle `/etc/xdg/autostart`) listeler ve bir
*sistem* girdisini, `~/.config/autostart` içinde `Hidden=true` içeren kendi kopyasını tutarak
kapatır; bu, Sistem Ayarları’nın kullandığı yöntemle aynıdır, böylece ikisi neyin başladığı
konusunda hiç ayrışmaz:

```bash
python3 ~/.config/quickshell/caelestia/scripts/autostart.py --list
grep -H Hidden ~/.config/autostart/*.desktop
```

Etkin görünüp hiç başlamayan bir programın genellikle tam yol gerektiren bir `Exec` satırı vardır
ya da girdi `OnlyShowIn=` ile oturumun bildirmediği bir masaüstüne kısıtlanmıştır. Kullanıcının
kopyasını kaldırmak (`--remove NAME` ya da Nexus’taki, yalnızca kullanıcıya ait girdilerde
görünen çöp kutusu simgesi) paketin getirdiği hale geri döndürür.

<a id="317-the-privacy-indicator-does-not-appear"></a>

### 3.17 Gizlilik Göstergesi Görünmüyor

Durum alanındaki gizlilik simgesi yalnızca bir uygulama yakalama yaparken çizilir; çoğu zaman
görünmemesinin nedeni budur. İki şeyi bildirir:

- **Mikrofon**: her PipeWire yakalama akışı (`media.class` değeri `Stream/Input/Audio`). Bu
  düğümler yalnızca bir uygulama kayıt yaparken vardır, yani liste yanıtın kendisidir; kabuğun
  kendi yakalaması hariç tutulur, böylece simge "başka biri dinliyor" anlamına gelir.
- **Görüntü yakalama**: `PipewireStreamWatcher` tarafından bildirilen istemci görüntü akışları;
  ekran paylaşımı ve kamera açan uygulamalar. Kamera *aygıtları* bilerek hariç tutulur, çünkü bir
  `Video/Source` düğümü hiçbir şey ondan bakmıyorken bile vardır.

```bash
pw-dump | grep -B4 'Stream/Input/Audio'      # what the microphone row is built from
pactl -f json list source-outputs            # the same capture streams as PulseAudio sees them
```

Kamerayı ya da mikrofonu PipeWire yerine **doğrudan V4L2/ALSA üzerinden** açan bir uygulama bu
gösterge için görünmezdir: kabuk yalnızca ses ve görüntü sunucularının bildiği şeyi görebilir.
`xdg-desktop-portal` üzerinden yönlendirilen uygulamalar (Firefox, Chromium, Zoom, OBS) bir akışı
açık tuttukları sürece bildirilir. Simge *Nexus → Paneller → Durum simgeleri* içinde etkin olduğu
halde hiç görünmüyorsa, uygulama kayıt yaptığını söylerken `pw-dump` çıktısında bir
`Stream/Input/Audio` düğümü arayın; orada olmayan bir düğüm, kabuğa bildirilmemiş bir yakalamadır.

<a id="318-storage-page-is-empty-or-a-mount-does-nothing"></a>

### 3.18 Depolama Sayfası Boş ya da Bağlama Hiçbir Şey Yapmıyor

Sayfa `lsblk` çıktısını listeler ve GNOME Diskler ile Dolphin’in kullandığı yol olan `udisksctl`
üzerinden bağlar; bu yüzden yanıt her zaman yarım bağlanmış bir dosya sistemi değil, bir polkit
sorusu ya da bir rettir:

```bash
python3 ~/.config/quickshell/caelestia/scripts/disks.py    # what the page shows
udisksctl mount -b /dev/sdb1                               # what a toggle runs
journalctl -u polkit --since "5 min ago"                   # when it was refused
```

Döngü aygıtları, zram, takas ve device-mapper iç aygıtları bilerek süzülür; sistemin üzerinde
çalıştığı dosya sistemleri (`/`, `/boot`, `/usr`, `/var` noktalarına bağlı her şey) anahtarı
devre dışı olarak gösterilir: bunları ayırmak bir ayar sayfası işlemi değildir.

Liste disk başına bir satırdır ve dosya sistemleri onun altında yer alır, çünkü sayfanın sunduğu
her eylem bir disk eylemidir: **Çıkar**, diskte `udisksctl power-off -b` çalıştırır ve hiç dosya
sistemi olmayan çıkarılabilir bir disk (hiç biçimlendirilmemiş bir bellek çubuğu) yine listelenir
ve çıkarılabilir. İçinde disk olmayan bir optik sürücü listelenmez, çünkü üzerinde işlem
yapılacak bir şey yoktur.

*lsblk hiçbir disk bildirmedi* diyen bir sayfa ile hata gösteren bir sayfa farklı yanıtlardır:
`python3`, `lsblk` ya da betiğin kendisi eksik olduğunda betik hiçbir şey yazdırmaz ve başarısız
olur; bu hata boş bir makine olarak bildirilmek yerine gösterilir.

<a id="319-a-captive-portal-is-not-detected-or-its-page-does-not-open"></a>

### 3.19 Bir Giriş Portalı Algılanmıyor ya da Sayfası Açılmıyor

Algılama NetworkManager’ın kendi kararıdır ve oturum açma adresi plasma-nm’nin bulduğu yolla
bulunur; bilinen bir adres istenir ve yönlendirmenin nereye gittiği okunur:

```bash
nmcli -t -f CONNECTIVITY general                            # full | portal | limited | none
curl -sS -m 6 -o /dev/null -w '%{url_effective}' http://networkcheck.kde.org/
```

*Nexus → Ağ* içindeki **Oturum açma sayfasını aç** satırı yalnızca NetworkManager `portal`
bildirirken görünür. Görünüp hiçbir şey açılmıyorsa yukarıdaki ikinci komut nedenini söyler:
hâlâ denetim adresi olan bir adres, isteği hiçbir şeyin yakalamadığı anlamına gelir (yani
açılacak bir sayfa yoktur) ve satırın kendi durum satırı bu durumda curl’ün iletisini gösterir.
HTTP’yi yönlendirmeden trafiği bir DNS yanıtıyla sınırlayan bir erişim noktası otomatik olarak
izlenemez; adresini elle açın.

<a id="320-the-dock-menu-lists-no-recent-files"></a>

### 3.20 Rıhtım Menüsünde Son Dosyalar Listelenmiyor

Atlama listesi, uygulamanın `~/.local/share/recently-used.xbel` içindeki kendi geçmişidir; bu,
her araç takımının yazdığı ve Plasma’nın son belgeler çalıştırıcısının okuduğu freedesktop
listesidir. Bir dosya yalnızca onu açarken kendini kaydeden bir uygulamanın altında görünür; bu
yüzden yer imi eklemeyen bir programın hiç atlama listesi olmaz:

```bash
python3 ~/.config/quickshell/caelestia/scripts/recents.py --limit 5 --app org.kde.spectacle
grep -c '<bookmark ' ~/.local/share/recently-used.xbel
```

Dosyası o zamandan beri silinmiş girdiler atılır, `http://` yer imleri de atılır; çünkü atlama
listesi yeniden açılabilecek şeylerin listesidir. Menü beş tane ister.

Liste, o uygulamanın kendi geçmişidir ve o uygulamanın kendi sırasındadır: aynı dosya iki
uygulama tarafından açıldığında her biri kendi ziyaretini kaydeder ve atlama listesi, başka bir
şey onu daha sonra açtı diye dosyayı atmak yerine o uygulamanın yaptığı ziyareti tutar.

<a id="321-a-timer-did-not-fire-or-disappeared"></a>

### 3.21 Bir Zamanlayıcı Çalmadı ya da Kayboldu

Zamanlayıcılar geri sayımlardır; araçlar çekmecesinde (*Zamanlayıcılar başlıklı kart*), kabuk
yeniden başlatmaları arasında `~/.local/state/caelestia/timers.json` içinde ve komut satırında
bulunurlar:

```bash
caelestia shell timers startFor 25m "take the bread out"   # a duration as typed
caelestia shell timers list                                # what is running, seconds left
caelestia shell timers toggleActive                        # pause or resume the timer on the card
caelestia shell timers cancel <id>                         # the id from list
caelestia shell timers clear                               # all of them
```

Karttaki alan bir süre kutusu değil, bir tuş takımıdır: birimleri değil rakamları sayar. İki ya
da daha az rakam saniyedir, dörde kadar rakam dakika ve saniyedir, bunun ötesinde alana bir saat
sütunu eklenir; yani `30` yarım dakika, `300` 3:00 ve `10300` 1:03:00 olur. Komut satırı diğer
dilbilgisini korur, çünkü bir komut satırında `25m` yazacak yer vardır: orada çıplak bir sayı
dakikadır, `90s` doksan saniyedir ve `1h30` bir buçuk saattir.

Kart, büyük yazıyla tek bir geri sayımı (sabitlenmiş zamanlayıcıyı ya da en erken biteni),
ne kadarının geçtiğini gösteren bir çubukla ve altında Başlat/Duraklat ile Sıfırla düğmeleriyle
gösterir. Diğerleri aşağıda, her biri kendi duraklatma, sabitleme ve iptal düğmesiyle listelenir.
Başlat/Duraklat büyük yazıdaki geri sayıma etki eder: hiçbir şey çalışmıyorken yazılanı başlatır,
aksi halde o geri sayımı durdurur ya da yeniden başlatır.

Saklanan şey zamanlayıcının kalan süresi değil, *bittiği* andır; bu yüzden kabuğu yeniden
başlatmak geri sayımı baştan başlatmaz. Duraklatılmış bir zamanlayıcı bunun istisnasıdır, çünkü
saati bilerek durdurulmuştur: kalan saniyelerini saklar ve duraklatılmış olarak geri gelir. Kabuk
çalışmıyorken bitiş anı geçen bir zamanlayıcı, hepsini tek tek yeniden oynatmak yerine bir sonraki
başlangıçta bir kez bildirilir ("kabuk çalışmıyorken 2 zamanlayıcı bitti"). Kabuk çalışırken biten
zamanlayıcıların her biri kendi iletisiyle duyurulur, çünkü o ileti hâlâ yeni bir haberdir.

Biten bir zamanlayıcı *Zamanlayıcılar* adıyla bir bildirim gösterir; yani diğerleriyle aynı
kurallara uyar: Rahatsız Etmeyin açık değilse bir afiş ve bir uyarı sesi. Ayrıca yanıtlanana kadar
bir alarmı tekrarlar; böylece başka bir odada kurulmuş bir zamanlayıcı fark edilir. *Nexus → Sistem
Hizmetleri → Zamanlayıcılar*, sistemin kendi seslerinden hangisinin çalınacağını, kaç saniye
tekrarlanacağını (0 susturur) ayarlar ya da zamanlayıcı sıfırlanana kadar sürmesini sağlar. Sesler
KDE’nindir ve `/usr/share/sounds` içinden okunur; yani liste o makinede ne kuruluysa odur, artık
bulunmayan bir ses kabuğun bildirim sesine geri döner. Karttaki *Sıfırla* ya da `timers clear`
her iki durumda da onu durdurur.

Bir süre yazıp Enter’a basmak zamanlayıcıyı başlatır; alanı öylece bırakmak başlatmaz, böylece
başka bir yere tıklamak kimsenin istemediği bir zamanlayıcıyı başlatamaz.
Kart *Nexus → Araçlar paneli → Zamanlayıcılar* ile tamamen gizlenebilir; zamanlayıcılar çalışmaya
devam eder, yalnızca çekmecede görünmezler.

<a id="322-where-unit-and-currency-conversion-lives"></a>

### 3.22 Birim ve Döviz Dönüştürme Nerede

Başlatıcıda. Başlatıcının hesap makinesi, birim ve döviz sorularını ifade olarak yanıtlayan
`libqalculate` ile çalışır: `10 km to miles`, `3 tbsp in ml` ya da `20 usd in eur` yazmak
dönüştürülmüş değeri verir ve <kbd>Enter</kbd> onu kopyalar.

```bash
qalc "10 km to miles"        # the same answer from a terminal
```

`libqalculate` kabuk eklentisinin zorunlu bir bağımlılığıdır; bu yüzden bu özellik kabuğun
çalıştığı her yerde çalışır. Döviz kurları `qalc` aracının bildiği kaynaklardan gelir ve onlara
ulaşamadığında eskir; `qalc -e "20 usd in eur"`, hesabını göstermesi istendiğinde kullandığı kuru
yazdırır.

<a id="4-runtime-issues--lock-screen"></a>

## 4. Çalışma Zamanı Sorunları — Kilit Ekranı

<a id="41-lock-screen-greeter-diagnostic"></a>

### 4.1 Kilit Ekranı Karşılayıcısı Tanılaması

Caelestia kilit ekranı, KDE’nin `kscreenlocker_greet` bileşeninin doğrudan yüklediği yerel bir KDE Plasma 6 kabuk paketi (`caelestia.desktop`) olarak çalışır.

**Tanılama komutları:**
```bash
# Verify Caelestia shell package is configured
kreadconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage"
# Expected output: caelestia.desktop

# Verify greeter files exist in local plasma shells directory
ls -la ~/.local/share/plasma/shells/caelestia.desktop/contents/lockscreen/LockScreenUi.qml

# Test and run the greeter in a window (non-blocking test)
/usr/lib/kscreenlocker_greet --testing
```

| Belirti | Neden | Çözüm |
|---|---|---|
| Standart Breeze kilit ekranı çıkıyor | `ShellPackage`, bir KDE güncellemesi ya da tema değişikliğinden sonra sıfırlandı. | `caelestia.desktop` mevcutsa Caelestia otomatik başlatması (`caelestia-autostart.sh`) bunu bir sonraki oturum açılışında kendiliğinden onarır. Oturum içinde hemen geri yüklemek için: `kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop" && kwriteconfig6 --file kscreenlockerrc --group "Greeter" --key "Theme" --delete`. |
| Kilit ekranı açılmıyor ya da çöküyor | `~/.local/share/plasma/shells/` içindeki karşılayıcı dosyaları eksik ya da bozuk. | `BUNDLE_DIR=. ./scripts/08-build-shell.sh` ya da `cp -r src/kde/shells/caelestia.desktop ~/.local/share/plasma/shells/` ile yeniden yerleştirin. |
| Kilit ekranı duvar kâğıdı hatası gösteriyor | `kscreenlockerrc` içinde eskiden kalma `PlasmaApplicationWallpaper` var. | WallpaperPlugin değerini sıfırlayın: `kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin "org.kde.image"`. |
| Profil resmi yok | `~/.face` yok ve sistemde kullanıcı avatarı ayarlanmamış. | Avatar görselinizi `~/.face` konumuna koyun ya da KDE Sistem Ayarları → Kullanıcılar içinden bir avatar ayarlayın. |

<a id="5-configuration-issues"></a>

## 5. Yapılandırma Sorunları

<a id="51-darkly-theme-not-applied"></a>

### 5.1 Darkly Teması Uygulanmıyor

| Belirti | Neden |
|---|---|
| Plasma biçemi değişmedi | Yapılandırma menüsünde `APPLY_DARKLY` değeri `false` yapıldı |
| Pencere dekorasyonları eksik | Kurulum programı, Plasmyr dekorasyonu kuruluysa `org.kde.plasmyr` kullanır, aksi halde `org.kde.darkly` kitaplığını dener ve sessizce `org.kde.breeze` değerine geri döner |
| `lookandfeeltool --apply "Darkly"` başarısız oldu | `darkly` paketi kurulu olmayabilir (AUR/COPR/önceden derlenmiş paketler) |

**Elle uygulama:**
```bash
kwriteconfig6 --file kwinrc --group "org.kde.kdecoration2" --key "library" "org.kde.darkly"
kwriteconfig6 --file kwinrc --group "org.kde.kdecoration2" --key "theme" "@darkly"
qdbus6 org.kde.KWin /KWin reconfigure
```

<a id="52-kde-osd-still-showing"></a>

### 5.2 KDE OSD Hâlâ Görünüyor

İnce ayar betiği OSD’yi `plasmarc`, `kdeglobals`, `plasmanotifyrc`, `powerdevilrc` ve `kmixrc` içinde kapatır. OSD hâlâ görünüyorsa:

```bash
systemctl --user restart plasma-plasmashell
```

Bazı KDE sürümleri (6.1 ile 6.2) biraz farklı yapılandırma anahtarları kullanabilir.

<a id="53-wrong-number-of-virtual-desktops"></a>

### 5.3 Sanal Masaüstü Sayısı Yanlış

Kurulum programı çalıştığında, yalnızca o zaman, **5 masaüstü** yapılandırır: sistem güncellemesi sayıya asla dokunmaz. Kendi seçtiğiniz bir sayıya (KWin’in varsayılanı olan `1` dışındaki her değere) kurulumda bile dokunulmaz.

- 5 masaüstünü yeniden uygulamak için sayıyı yeniden `1` yapın (ya da `[Desktops]` grubundan `Number` anahtarını kaldırın) ve kurulum programını çalıştırın: `bash scripts/setup.sh` ya da paketle kurulumda `caelestia install`
- Kaldırma programı masaüstü sayısını `1` değerine sıfırlar

<a id="54-keyboard-shortcut-conflicts"></a>

### 5.4 Klavye Kısayolu Çakışmaları

Caelestia’nın `GlobalShortcut` sistemi `kglobalacceld` kullanır. Başka bir uygulamayla çakışan bir kısayol kaydettiğinde bağı "çalar" ve şu dosyaya kaydeder:

```text
${XDG_CONFIG_HOME:-~/.config}/caelestia/stolen-shortcuts.json
```

**Kısayollar eksik ya da yanlışsa:**
```bash
rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/stolen-shortcuts.json"
systemctl --user status plasma-kglobalaccel.service
```

Eski bir sürümün `XDG_CONFIG_HOME` değerini yok saydığı için `~/.config/caelestia/` içinde bıraktığı dosya artık okunmaz. `XDG_CONFIG_HOME` değerini `~/.config` dışında bir yere ayarladıysanız bu kalıntıyı elle kaldırın.

`keyd` etkinse ve Meta+1..5 tuşlarını yönetiyorsa ince ayar betiği, çakışmaları önlemek için bu tuş birleşimlerinin KWin bağlarını atlar.

<a id="55-keep-awake-comes-back-after-a-restart--how-to-turn-it-off-for-good"></a>

### 5.5 Uyanık Tut Yeniden Başlatmadan Sonra Geri Geliyor: Kalıcı Olarak Nasıl Kapatılır

"Uyanık tut", bir ayar değil çalışma zamanı durumu olduğu için yapılandırmanın dışında,
`${XDG_RUNTIME_DIR:-/tmp/caelestia-$USER}/caelestia-keepawake.json` içinde saklanır: kabuk onu her
değişiklikte yazar ve başlangıçta geri okur; böylece kabuğu yeniden başlatmak (ya da çöküp yeniden
başlaması) uzun bir derleme sürerken makineyi sessizce boşta kalma zamanlayıcılarına geri vermez.
Çalışma zamanı dizini her açılışa özeldir; bu yüzden yeniden başlatma ya da yeni bir oturum açılışı
onu kapalı olarak başlatır; yeniden başlatmadan sağ çıkan bir engelleyici makinenin hiç uykuya
dalmamasına yol açardı.

```bash
caelestia shell idleInhibitor isEnabled    # what the shell currently believes
caelestia shell idleInhibitor disable      # the normal way, writes the file
caelestia shell idleInhibitor setFor 1800  # stay awake for half an hour, then let go
caelestia shell idleInhibitor remaining    # seconds left, or -1 while it has no end
rm -f "${XDG_RUNTIME_DIR:-/tmp/caelestia-$USER}/caelestia-keepawake.json"   # or forget it until the next restart
```

Dosya kalan süreyi değil, kipi ve tutmanın bittiği anı saklar; bu yüzden bir saatlik bir tutma,
kabuk yeniden başladıktan sonra kalan süresini korur; baştan başlamaz ve kabuk kapalıyken bitiş
anı geçmiş bir tutma kapalı olarak geri gelir.

Engelleyici bir Wayland boşta kalma engelleyicisidir; bu yüzden ne `systemd-inhibit --list`
çıktısında ne de güç ayarlarında görünür; onu yalnızca kabuk bilir.

<a id="56-the-proxy-page-changes-nothing-for-a-program"></a>

### 5.6 Vekil Sunucu Sayfası Bir Program İçin Hiçbir Şeyi Değiştirmiyor
*Nexus → Ağ → Vekil sunucu*, `${XDG_CONFIG_HOME:-~/.config}/kioslaverc` içine `[Proxy Settings]`
yazar, çünkü KIO uygulamalarının (Plasma, Dolphin, Konsole ve KIO üzerine kurulu diğer her şey)
okuduğu dosya budur:

```bash
python3 ~/.config/quickshell/caelestia/scripts/proxy.py --get
grep -A6 '\[Proxy Settings\]' ~/.config/kioslaverc
```

Bir kabuktan başlatılan programlar bunun yerine `http_proxy` ve benzerlerini devralır; bu yüzden
yeniden başlatılana kadar ortamlarının söylediğini kullanmaya devam ederler; kipi *Ortam
değişkenlerini kullan* olarak değiştirmek KDE’nin de bunları okumasını sağlar. Sayfa yalnızca kendi
anahtarlarını düzenler, dosyadaki diğer tüm bölümlere, yorumlara ve bilinmeyen anahtarlara dokunmaz
ve dosyayı tek adımda değiştirir: başarısız bir yazma işlemi eski `kioslaverc` dosyasını bozulmadan
bırakır ve dosyayı boşaltmak yerine bunu sayfada söyler.

<a id="57-toasts-appear-in-the-wrong-corner"></a>

### 5.7 Bildirim Balonları Yanlış Köşede Çıkıyor

Bildirim balonları odaklı ekranın bir köşesinde üst üste dizilir. *Nexus → Bildirimler → Bildirim
balonları → Köşe* **otomatik**, sol üst, sağ üst, sol alt ve sağ alt seçeneklerini sunar;
**otomatik**, kabuğun her zaman kullandığı köşedir: alt kenar, çubuk alttaysa sol tarafta, çubuk
bir yan kenardaysa çubuğun uzağında; bu yüzden satır değiştirilene kadar hiçbir şey yer
değiştirmez. Satırdaki sıfırlama düğmesi anahtarı siler ve seçimi otomatiğe geri verir.

Yığın, sabitlendiği kenardan uzağa doğru büyür: üst köşeden aşağıya, alt köşeden yukarıya, en
yenisi en dışta. Sol ya da sağ köşe, kenar çubuğu o tarafta açıkken ona yer açar; alt köşe de
araçlar çekmecesi altta açıkken ona yer açar.

<a id="58-where-the-corner-radii-come-from"></a>

### 5.8 Köşe Yuvarlaklıkları Nereden Geliyor

İki tür köşe vardır ve her birinin tek bir sahibi vardır:

* **Kabuğun kendi yüzeyleri.** Çekmecenin çerçevesi ve içinde çizilen yüzey aynı değeri,
  `border.rounding` değerini kullanır (varsayılan 25, yuvarlatma için `border.smoothing`).
  Bilerek tek bir sayıdır: içindeki panelden farklı yuvarlatılmış bir çerçeve her köşede ince bir
  duvar kâğıdı şeridi bırakır; 25 ile sabit kodlanmış 28 arasındaki uyuşmazlık da bunu yapar.
  `border.rounding` değerini değiştirmek ikisini birden değiştirir.
* **Bir yüzeyin içindeki kartlar ve satırlar** `Tokens.rounding.*` kullanır (kart için 16,
  gruplanmış liste için 28, hap için `full`). Bunlar görünüm yuvarlatma ölçeğini izler, bu yüzden
  ölçek değiştiğinde birlikte değişirler.

Kendi başına bir yüzey olan her şey (*adalar* açıkken çubuk adası) bir belirteç yarıçapı korur,
çünkü çevresinde hizalanacağı bir çerçeve yoktur.

<a id="6-network--proxy-issues"></a>

## 6. Ağ ve Vekil Sunucu Sorunları

<a id="61-package-repository-problems"></a>

### 6.1 Paket Deposu Sorunları

Kurulum programı yansı listelerini değiştirmez ya da paket depolarını ayrı bir adım olarak yenilemez. Paket kurulumu başarısız olursa, dağıtımınızda yapılandırılmış depolara erişilebildiğini denetleyin ve yeniden denemeden önce onları dağıtımın olağan araçlarıyla yenileyin.

<a id="62-git--submodule-failures"></a>

### 6.2 Git / Alt Modül Hataları

`src/dots` alt modülü kritiktir. Getirilemezse:

```text
[ERR] src/dots is still empty, and the installer cannot deploy without it.
```

02a adımı, bunu bildirmeden önce alt modülün içeriği olup olmadığını denetler ve onu başka yollarla yeniden getirir: olağan bir güncelleme, ardından kayıtlı adresin eşitlenip yeniden güncellenmesi, ardından zorlanmış bir güncelleme ve son olarak `.gitmodules` dosyasının kaydettiği adresten düz bir klonlama. Yani bu ileti dördünün de denendiği ve hepsinin başarısız olduğu anlamına gelir; bu da genellikle GitHub’a ulaşamayan bir ağ ya da yazılamayan bir çalışma kopyasıdır.

Bu bir **kesin hatadır**: kurulum programı yapılandırma yerleştirme aşamasını geçemez. Alt modülü elle getirin ve adımı yeniden çalıştırın:

```bash
git -C ~/caelestia-kde submodule update --init --recursive src/dots
bash ~/caelestia-kde/scripts/02a-submodules.sh
```

`/mnt/hgfs/` altına bağlanan paylaşımlı klasör salt okunurdur; bu yüzden oradan çalıştırılan bir kurulum hiçbir şey getiremez: önce depoyu yazılabilir bir dizine klonlayın.

**Bir vekil sunucunun arkasında mısınız?**
```bash
git config --global http.proxy http://proxy:port
git config --global https.proxy http://proxy:port
export GIT_SSL_NO_VERIFY=1
```

<a id="63-aur-builds-fail-behind-proxy"></a>

### 6.3 AUR Derlemeleri Vekil Sunucu Arkasında Başarısız Oluyor

`makepkg -si` kaynakları çeşitli adreslerden indirir. `setup.sh` betiğini çalıştırmadan önce vekil sunucu ortam değişkenlerini ayarlayın:
```bash
export http_proxy=http://proxy:port
export https_proxy=http://proxy:port
export ALL_PROXY=http://proxy:port
```

<a id="64-the-wi-fi-icon-never-shows-full-strength"></a>

### 6.4 Wi-Fi Simgesi Hiçbir Zaman Tam Sinyal Göstermiyor

Çubuk bağlantının sinyalini NetworkManager’dan değil sürücüden (`iw dev <arayüz> link`) okur,
çünkü ikisi farklı değerler verir:

```bash
nmcli -t -f IN-USE,SIGNAL,SSID device wifi list | grep '^\*'   # NetworkManager's view
iw dev wlan0 link | grep signal                                 # the driver's view
```

NetworkManager, *bağlı* erişim noktasının gücünü o BSS’nin en son tarandığı anda alınmış bir
anlık görüntü olarak yayımlar. 6 GHz bir bağlantıda bu anlık görüntü bağlantının gerçek değerinden
çok daha düşük olabilir: yönlendiriciden 40 cm uzaktaki, -45 dBm ölçülen bir istemci %73 olarak
yayımlandı ve %73 üç çubuklu bir simgedir. Aynı SSID’nin 2,4 GHz radyosu genellikle %100 okunur;
simgeyi yanlış gösteren de budur: o, farklı bir banttaki farklı bir BSSID’dir.

Bu yüzden simge artık sürücüyü izler: -50 dBm ve üstü tam, -100 dBm ve altı boştur, aradaki
değerler doğrusaldır. Sürücü yanıt veremezse kabuk NetworkManager’ın yüzdesine geri döner; kabuk
başladıktan sonraki ilk saniyede, ilk ölçüm gelmeden önce gösterilen de budur.

Kurulum programı `iw` paketini diğer yardımcı paketlerle birlikte kurar, bu yüzden yeni bir kurulum
hiçbir şeye ihtiyaç duymaz. Bundan önce yapılmış bir kurulum eski yüzdeyle çalışmaya devam eder:

```bash
sudo pacman -S iw      # Arch
sudo dnf install iw    # Fedora
sudo apt install iw    # Debian / Ubuntu
```

Bağlantı kalitesi gerçekten kötü olan bir bağlantı yine daha az çubuk gösterir; güçlü bir ağın
zayıf bir radyosunda duran gezgin bir istemci de öyle.

<a id="7-kde--plasma-specific-issues"></a>

## 7. KDE ve Plasma’ya Özgü Sorunlar

<a id="71-legacy-qs-kwin-bridge-service"></a>

### 7.1 Eskiden Kalma qs-kwin-bridge Hizmeti

Eski `qs-kwin-bridge` Python arka plan hizmeti, yerel C++ eklentileri lehine artık **devre dışıdır**. Çalıştığını görürseniz:
```bash
systemctl --user disable --now qs-kwin-bridge.service
```

<a id="72-xdg-desktop-portal-kde"></a>

### 7.2 xdg-desktop-portal-kde

Kayıt yaması her kayıttan önce `plasma-xdg-desktop-portal-kde` hizmetini yeniden başlatır. Bu, şu durumlarda başarısız olabilir:
- Portal hizmeti maskelenmişse
- Kullanıcının systemd oturumu bozuk durumdaysa

<a id="73-ydotoold-on-screen-keyboard"></a>

### 7.3 ydotoold (Ekran Klavyesi)

`ydotoold`, `/dev/uinput` aygıtına erişim ister. Kurulum programı, aygıtı etkin oturum için
etiketleyen (`TAG+="uaccess"`) `/etc/udev/rules.d/70-uinput.rules` dosyasını yazar. Hiçbir gruba
ekleme yapılmaz ve aygıt oturumunuzun dışında çalışan programlara kapalı kalır.

**ydotoold çalışmıyorsa:**
- Kuralın var olduğunu ve `/dev/uinput` aygıtının bulunduğunu denetleyin (yoksa `sudo modprobe uinput`)
- Doğrulayın: `ls -la /run/user/$(id -u)/.ydotool_socket`
- Yeniden başlatın: `systemctl --user restart ydotoold.service`

Bu kuraldan eski kurulumlar bunun yerine kullanıcınızı `input` grubuna ekliyordu. Kurulum
programı eski kuralı değiştirirken bu üyeliği kaldırır ve değişiklik bir sonraki oturum
açılışınızda geçerli olur.

<a id="74-plasmyr-tiling-on-uninstall"></a>

### 7.4 Kaldırmada Plasmyr Döşemesi

Plasmyr kendi ayarlarını tutar; bu yüzden kaldırma programı `kwinrc` içindeki `plasmyrEnabled` değerine ve `plasmyr-git` paketine dokunmaz; artık istemiyorsanız paketi `sudo pacman -R plasmyr-git` ile kaldırın. Kullanıcıya özel Plasmyr betiği (Caelestia’nın Fedora ve Debian’da derlediği, `~/.local/share/kwin/scripts/plasmyr` içindeki kopya) kaldırılır ve devre dışı bırakılır. Kaldırma programı eski sürümlerin kullandığı `krohnkiteEnabled` değerini de kapatır.

<a id="75-kwin-script-injection-fails"></a>

### 7.5 KWin Betiği Yerleştirilemiyor

Eklenti, pencere izleme için geçici bir KWin betiği yerleştirir. KWin betik desteği kapalıysa:
```bash
qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript
```

<a id="76-the-login-screen-plasma-login-and-sddm"></a>

### 7.6 Oturum Açma Ekranı (Plasma Login ve SDDM)

Plasma 6.6 ve sonrası, KDE’nin SDDM çatalı olan Plasma Login ile açılır. İkisi farklı
yerlerde yapılandırılır ve kurulum programı kurulum sırasında bir dal seçer:

| | Plasma Login | SDDM |
|---|---|---|
| Nasıl anlaşılır | `plasmalogin.service` etkin/açık | `sddm.service` etkin/açık |
| Tema | yok: karşılayıcısı bir Plasma kabuğudur ve SDDM teması yüklemez | `/usr/share/sddm/themes/caelestia` |
| Duvar kâğıdı | `/etc/plasmalogin.conf` içinde `[Greeter][Wallpaper][org.kde.image][General] Image`; `plasmalogin` kullanıcısının `wallpapers/` dizinindeki bir kopyayı gösterir | temanın içindeki `assets/background` |
| Renkler | `plasmalogin` kullanıcısının kendi `~/.config/kdeglobals` dosyası ve onun `~/.local/share/color-schemes/` dizinindeki şema dosyaları | temanın içindeki `theme.conf` |
| Eşitleme yardımcısı | `/usr/local/bin/caelestia-greeter-sync` | `/usr/share/sddm/themes/caelestia/scripts/sync.sh` |

Karşılayıcı, ev dizininizi okuyamayan kendi sistem kullanıcısıyla çalışır; bu yüzden
gösterdiği her şeyin ona kopyalanması gerekir. Eşitleme yardımcısı bunu yapar ve
`~/.config/caelestia/cli.json` içindeki posthook aracılığıyla her duvar kâğıdı ya da renk
değişikliğinden sonra çalışır. Görüntü yöneticisini değiştiren bir kurulum, ikinci bir kanca
eklemek yerine mevcut kancasını değiştirir.

**Oturum açma ekranı Breeze renklerini gösteriyor ya da arka planı yok:**

```bash
# Which display manager is actually installed
command -v plasmalogin sddm

# Plasma Login: what the greeter is told to show
kreadconfig6 --file /etc/plasmalogin.conf --group Greeter --group Wallpaper \
    --group org.kde.image --group General --key Image

# SDDM: which theme each config source selects, last one read wins
grep -rn "Current=" /etc/sddm.conf /etc/sddm.conf.d/ /usr/lib/sddm/sddm.conf.d/ 2>/dev/null
ls /usr/share/sddm/themes/caelestia/theme.conf

# Re-copy the wallpaper and the scheme, then log out
sudo /usr/local/bin/caelestia-greeter-sync          # Plasma Login
sudo /usr/share/sddm/themes/caelestia/scripts/sync.sh   # SDDM
```

İki karşılayıcı da yapılandırmalarını başlarken okur; bu yüzden bir değişiklik hemen değil,
bir sonraki oturum kapatmada görünür.

**Görüntü yöneticisini değiştirdikten sonra:**

Yukarıdaki adım dalını çalıştığı anda seçer; bu yüzden makineyi başka bir yöneticiye geçirmek,
artık kullanılmayan karşılayıcıyı yapılandırılmış halde bırakır. Makinenin hangi yöneticiyle
açıldığı önce `/etc/systemd/system/display-manager.service` dosyasından okunur; bu yüzden iki
birimin de hâlâ etkin olması onu yanlış dala göndermez. Hizmetleri değiştirin, adımı yeniden
çalıştırın ve yeniden başlatın:

```bash
sudo systemctl disable plasmalogin.service    # the manager being switched away from
sudo systemctl enable sddm.service
caelestia login-screen                        # configure the manager that boots now
```

`caelestia login-screen`, makinenin açıldığı görüntü yöneticisi için kurulum programının
çalıştırdığı adımın aynısını çalıştırır. Temayı zaten var olan varyantta kurar; bu yüzden
`SDDM_THEME_VARIANT=mini` ile yapılmış bir kurulum mini varyantta kalır.

**Oturum açma ekranı donuyor ya da karşılayıcı sürekli çöküp yeniden başlıyor:**

SDDM 0.21 ve sonrası, temanın istediği karşılayıcı ikili dosyasını çalıştırır: temanın
`metadata.desktop` dosyasındaki `QtVersion=6`, `sddm-greeter-qt6` çalıştırır; başka her değer
(anahtarın olmaması da dahil) Qt 5 karşılayıcısını çalıştırır. Arch ve CachyOS bu karşılayıcıyı
`sddm` paketine, `qt5-declarative` yalnızca isteğe bağlı bir bağımlılık olacak şekilde derler;
bu yüzden karşılayıcı `libQt5Quick.so.5: cannot open shared object file` hatası ve 127 çıkış
koduyla ölür ve SDDM oturum açma ekranı çizmek yerine onu yeniden başlatır. Caelestia’nın teması
Qt 6’dır ve kurulum programı onu ancak istediği karşılayıcının var olduğunu denetledikten sonra
seçer; bu denetim başarısız olursa tema kurulur ama seçilmez ve çıktı eksik olan karşılayıcının
adını verir.

```bash
# What the theme asks for, and whether that greeter is installed
grep -rn '^QtVersion' /usr/share/sddm/themes/*/metadata.desktop
command -v sddm-greeter-qt6

# What the greeter last said (the theme it was told to load, and why it stopped)
journalctl -b -u sddm --no-pager | tail -n 40
```

Çöken karşılayıcıda zaten takılı kalmış bir makine bir TTY’den (`Ctrl+Alt+F3`) ya da
`systemd.unit=multi-user.target` ile açılarak kurtarılır. SDDM’yi durdurun, temayla karşılayıcıyı
uyumlu hale getirin ve yeniden başlatın. Qt 6 isteyen bir tema `sddm-greeter-qt6` gerektirir;
0.21’den eski bir SDDM’de bu yoktur: SDDM’yi yükseltin ya da `[Theme] Current` içinde
karşılayıcıyla uyumlu bir tema seçin. Arch ve CachyOS’ta diğer çıkış yolu `qt5-declarative`
kurmaktır: bu, Qt 5 karşılayıcısını onu isteyen Qt 5 temaları için çalışır hale getirir; o
isteğe bağlı bağımlılık da bunun içindir.

<a id="77-installer-window-rules"></a>

### 7.7 Kurulum Programının Pencere Kuralları

Kurulum programı `~/.config/kwinrulesrc` dosyasına öncelik sırasıyla beş grup yazar:
`caelestia-shell-opacity` kabuğun kendi üst düzey pencerelerini tam opak tutar,
`caelestia-xwaylandvideobridge`, `xwaylandvideobridge` penceresini saydam, ortalanmamış ve
pencere değiştiricilerle görev çubuklarının dışında tutar (Fedora gibi dağıtımlarda ortada siyah
bir kutu çıkması hatasını çözer; bkz. [sorun #1006](https://github.com/caelestia-kde/caelestia/issues/1006)),
`caelestia-pip` başlığı `Picture(-| )in(-| )[Pp]icture` ile eşleşen pencereleri diğerlerinin üstünde tutar,
`caelestia-dialogs` iletişim kutularını ortalanmış yerleşime zorlar ve `caelestia-opacity` normal
pencerelere ve iletişim kutularına yüzde 95 etkin olmayan opaklık verir. KWin kuralları yukarıdan
aşağıya değerlendirdiği ve öznitelik çakışmalarını ilk eşleşen kazanır ilkesiyle çözdüğü için özel
kurallar bilerek genel kapsayıcı kurallardan önce dizinlenir. Opaklık etkinlik durumuna göre ayrı
bir anahtardır; bu yüzden bir pencere yalnızca odaklı değilken karartılır ve Sistem Ayarları’nda
seçilen bir yerleşim ilkesiyle çelişebilecek olan kural iletişim kutusu kuralıdır.

`caelestia-opacity` genel kapsayıcı bir kuraldır: kimsenin odaklamadığı her normal pencereyi ve
iletişim kutusunu, kabuğun kendi üst düzey pencereleri de dahil (onlar da pencere olduğu için)
karartır. Başlatıcı kabuğun içinde çalışır; bu yüzden onu açmak, hiçbir şeyden uzaklaşılmadan
klavyeyi Nexus’tan alır ve Nexus arkasındaki duvar kâğıdının üzerinde yüzde 95’e kararır: parlak
bir duvar kâğıdında ayarlar penceresi başlatıcı açıkken gözle görülür biçimde açılır ve
kapandığında yeniden koyulaşır. `caelestia-shell-opacity` bu pencereleri `wmclass` ile
(`quickshell`, alt dize eşleşmesi) eşleştirir ve aynı anahtarları yüzde 100’e zorlar. Hem dosyada
hem dizinde önce gelmesi gerekir, çünkü genel kapsayıcı kural aynı opaklık anahtarlarını zorlar ve
bir anahtarla ilk eşleşen kural kazanır; `caelestia-opacity` kuralından sonra yazılmış bir kopyası
hiçbir zaman uygulanmaz.

Bir grup yalnızca dizin onu adlandırıyorsa etkili olur. `[General] rules=`, KWin’in kural
gruplarını yüklediği listedir; dosyada bulunan ama bu listede olmayan bir grup hiçbir zaman
yüklenmez; KWin dosyayı bir sonraki kaydedişinde de silinir. Kurulum programı listeyi önce
kullanıcının mevcut kuralları, ardından öncelik sırasıyla Caelestia’nın kuralları gelecek ve
`count` girdi sayısına ayarlanacak şekilde yazar; böylece kullanıcının kendi kuralları korunur ve
önceliğini sürdürür. Grup adları ve sıraları tek bir yerde, hem kurulum adımının hem de
`uninstall.sh` betiğinin okuduğu `scripts/lib/kwin-rules.sh` dosyasında yazılıdır: ikinci bir
kopya, bir grubun dosyaya yazılıp hiç değerlendirilmemesine yol açar.

Bir değeri geri okumak için:

```bash
kreadconfig6 --file kwinrulesrc --group caelestia-shell-opacity --key opacityinactive
kreadconfig6 --file kwinrulesrc --group caelestia-opacity --key opacityinactive
kreadconfig6 --file kwinrulesrc --group caelestia-dialogs --key placement
kreadconfig6 --file kwinrulesrc --group caelestia-pip --key above
kreadconfig6 --file kwinrulesrc --group caelestia-xwaylandvideobridge --key opacityinactive
kreadconfig6 --file kwinrulesrc --group General --key rules
```

Kuralları kaldırmak için dosyadan beş `[caelestia-...]` bölümünü silin ya da her grubu açan
anahtarı silin. Silinen bir grubun dizinden de çıkması gerekir; yoksa liste, grubu artık olmayan
bir adı tutar ve `count` onunla eşleşmez. `uninstall.sh` anahtarları kaldırır, beş adı listeden
çıkarır, `count` değerini yeniden yazar ve hiç ad kalmayınca iki dizin anahtarını da siler. KWin
kwinrulesrc dosyasını izlemez, bu yüzden yeniden yükleme isteğe bağlı değildir:

```bash
kwriteconfig6 --file kwinrulesrc --group caelestia-shell-opacity \
    --key opacityinactiverule --delete
kwriteconfig6 --file kwinrulesrc --group caelestia-opacity \
    --key opacityinactiverule --delete
kwriteconfig6 --file kwinrulesrc --group caelestia-dialogs \
    --key placementrule --delete
kwriteconfig6 --file kwinrulesrc --group caelestia-pip --key aboverule --delete
kwriteconfig6 --file kwinrulesrc --group caelestia-xwaylandvideobridge \
    --key opacityinactiverule --delete
qdbus6 org.kde.KWin /KWin reconfigure
```

Bu komutlar her grubun eylemi olan `*rule` anahtarını siler. Eşleşme anahtarları geride kalır ve
eşleşen ama hiçbir eylem taşımayan bir grup KWin açısından boştur: KWin, böyle bir kuralı eşleştiği
bir pencere kapandıktan sonra atar; yani kalıntı zararsızdır.

Zaten açık olan bir pencere, bir kuralın ona zorladığı değeri korur. Opaklık ve üstte tutma
pencerenin kendisine ayarlanır; bu yüzden açık bir pencere, kurallar kaldırıldıktan sonra da
kapatılıp yeniden açılana ya da başka bir kural değeri geri zorlayana kadar karartılmış ya da
sabitlenmiş kalır. Yalnızca kaldırmadan sonra oluşturulan pencereler temiz başlar.

Kurulum programı kuralları her zaman uygular; `APPLY_WINDOW_RULES=false`, adımı elle çalıştırmak
için bir geçersiz kılmadır (`APPLY_WINDOW_RULES=false bash ./scripts/setup.sh`).
`WINDOW_OPACITY`, opaklık kuralının yazdığı yüzdeyi değiştirir.

<a id="78-quick-share-cannot-receive-files"></a>

### 7.8 Quick Share Dosya Alamıyor

Her şeyden önce iki aygıtın da aynı ağda olması gerekir. Yakındaki bir aygıt bu makineyi Avahi’nin
yerel bağlantıda yayımladığı bir mDNS duyurusu aracılığıyla bulur ve çözdüğü adrese bağlanır; bu
yüzden mobil veri kullanan, başka bir Wi-Fi ağında olan ya da aynı SSID’de AP/istemci yalıtımı
arkasında duran bir telefon ona hiç ulaşamaz; bu makinedeki bir VPN de adı, diğer aygıtın
yönlendiremeyeceği bir adrese çözer. Buradaki hiçbir şey diğer aygıtın ağını göremez; bu yüzden
kabuk bunları bu makinede bozuk olan bir şeyden ayırt edemez; Bluetooth üzerinden keşif de yanlış
ağda çalışmaya devam eder; ulaşılamayan bir aygıtın listede yine de görünmesinin nedeni budur.

Gönderme çalışıyor, alma çalışmıyor: diğer aygıt görünür ve göndermek ister, ama gelen dosya
bildirimi çıkmaz ve aktarım zaman aşımına uğrar. Gelen bir bağlantının ulaşması için kabuğun
dışında iki şeyin doğru olması gerekir ve ikisi de kabuğun tarafından sessizce başarısız olur:
hiç izin verilmeyen bir bağlantı, hiç denemeyen bir aygıtla tıpatıp aynı görünür.

Birincisi Avahi arka plan hizmetidir. Yakındaki bir aygıtın bu makineyi çözdüğü mDNS duyurusunu
taşır; o olmadan bağlanılacak bir şey yoktur. İkincisi güvenlik duvarıdır. Aktarım dinleyicisi,
önceden bir kural yazılabilsin diye sabit bir bağlantı noktasına bağlanır; o bağlantı noktasının
tek bir tanımı vardır: eklenti derlemesinin dinleyiciye gömdüğü ve kurulum adımının güvenlik
duvarında aynı bağlantı noktasını açmak için okuduğu `shell/scripts/quickshare-port`. Kurulum
yardımcısına `--port` olarak ulaşır. Rastgele bir bağlantı noktasındaki dinleyici ancak kabuk
çalışırken açılabilirdi; bu da her başlangıçta yönetici yetkisi gerektirirdi.

`scripts/06-services.sh` kaynaktan kurulum sırasında ikisini de yapar. Paketle kurulum bunları
kabuğa bırakır, çünkü bir paket kullanıcının haberi olmadan bir sistem hizmetini etkinleştirmemeli
ya da bir bağlantı noktası açmamalıdır. Orada, Quick Share ilk kez açıldığında kabuk sistemi
`/usr/lib/caelestia/scripts/quickshare_setup.sh --status` ile denetler ve bir şey eksikse
düzeltmek için `pkexec` aracılığıyla izin ister. Quick Share ayarlar sayfasındaki (Nexus → Hizmetler
→ Quick Share) **Quick Share kurulumu** satırının arkasında da aynı yardımcı vardır; denetim
reddedildiyse, güvenlik duvarı sonradan değiştiyse ya da kural kümesi root olmadan okunamadığı
için rapor `SETUP=unknown` diyorsa geri dönüş yolu budur. Satır bildiğini söyler: raporun bağlantı
noktasını göremediği durumda, doğrulayamadığı bir başarıyı iddia etmek yerine bağlantı noktasının
yeniden denetlenemediğini bildirir.

Bu yol, kabukla birlikte gelen kopya değildir. Kaynaktan kurulum kabuğu kullanıcının ev dizininde
tutar ve `pkexec`’e kullanıcının yeniden yazabileceği bir dosya verilirse yeniden yazılmış hali root
olarak çalışırdı; bu yüzden `scripts/08-build-shell.sh`, yetki yükselttiği iki yardımcıyı
(`quickshare_setup.sh` ve `ollama_setup.sh`) root’a ait olarak `/usr/lib/caelestia/scripts/`
içine kurar. Kabuk yalnızca root’a ait ve başka kimsenin yazamadığı bir kopyanın yetkisini
yükseltir; böyle bir kopya yoksa yardımcının eksik olduğunu söyler ve çözüm olarak yeniden kurmayı
önerir. Bu değişiklikten beri yeniden kurulmamış mevcut bir çalışma kopyası da aynı şekilde
okunur: `update.sh` betiğini ya da kurulum programını bir kez çalıştırın.

Makinenin ne bildirdiğini görmek için:

```bash
bash /usr/lib/caelestia/scripts/quickshare_setup.sh --status --port 65000
```

Rapor dört satırdır. `AVAHI` değeri `active`, `inactive`, `absent` ya da `unknown` olur,
`FIREWALL` sorumlu yöneticiyi adlandırır (`none`, `firewalld` ya da `ufw`), `PORT` değeri
`allowed`, `blocked` ya da `unknown`, `SETUP` değeri ise `ok`, `needed` ya da `unknown` olur.
Yalnızca `needed` için otomatik işlem yapılır; ufw `PORT=unknown` bildirir, çünkü kural kümesini
okumak root gerektirir ve orada tahmin yürütmek boş yere bir parola sorusu çıkarırdı.

Elle yapmak için yardımcıyı root olarak çalıştırın:

```bash
sudo /usr/lib/caelestia/scripts/quickshare_setup.sh --port 65000
```

Tekrar tekrar çalıştırılması güvenlidir: `avahi-daemon.service` hizmetini etkinleştirip başlatır
(olmazsa Debian’ın kullandığı `avahi-daemon.socket` birimine geri döner) ve aktarım bağlantı
noktasını mDNS ile birlikte firewalld ya da ufw hangisi çalışıyorsa ona ekler. Dokunmadığı şey,
root olmadan görünmeyen elle hazırlanmış bir `nftables` ya da `iptables` kural kümesidir; bunların
gelen TCP 65000 ve UDP 5353 trafiğine kendilerinin izin vermesi gerekir. Yöneticiye göre eşdeğeri:

```bash
systemctl enable --now avahi-daemon.service                       # the daemon

firewall-cmd --permanent --add-port=65000/tcp                     # firewalld, with
firewall-cmd --permanent --add-service=mdns                       # mDNS for discovery
firewall-cmd --reload

ufw allow 65000/tcp                                               # ufw
ufw allow 5353/udp
```

Daha düşük bir bağlantı noktası değil de 65000 seçilmesinin nedeni, Linux’un varsayılan geçici
bağlantı noktası aralığının (32768–60999) üstünde olmasıdır; böylece dinleyici giden bir
bağlantının yerel bağlantı noktasıyla hiç çakışmaz. Başka bir şey tarafından kullanılıyorsa Quick
Share dinleyemediğini bildirir ve kapalı kalır.

Gönderme: iki aygıt da artık dört haneli bir kod gösterir ve gönderen taraf, ikisinin eşleştiğini
onaylamadan göndermez. Kod el sıkışmanın kendisinden türetilir; bu yüzden bağlantıyı iki aygıt
arasında aktaran bir aygıt her iki uçta farklı bir kodla karşılaşır; kodları karşılaştırmanın
amacı da budur. Alan aygıttaki kod burada gösterilenle aynı değilse isteği reddedin; o, sizin
seçtiğiniz değil, araya girmiş bir aygıttır. Siz onaylamadan makineden hiçbir şey çıkmaz ve
yanıtsız bırakılan bir istek iki dakika sonra düşürülür.

<a id="79-plasma-audio-visualizer"></a>

### 7.9 Plasma Ses Görselleştiricisi

- **Kurulu değil:**
  Masaüstü görselleştiricisi bir kabuk modülü değil, `plasma-audio-visualizer` paketinden gelen bir Plasma bileşenidir. Önce onu kurun; Arch’ta AUR’dadır (`yay -S plasma-audio-visualizer`).
- **Boş yapılandırma:**
  Kabuk bileşeni `Double Reverse` ve `Single` gibi ön ayarlarla yönetir. Bileşeni Plasma’da düzenlemek sonucu `User Defined` olarak kaydeder, kabuk da bunu yeniden uygular. Yeni bir kurulum ön ayarı hiçbir şey göstermeyen *User Defined* durumunda bırakabilir; geri getirmek için başka bir ön ayar seçin.
- **Duvar kâğıdının arkasında kalıyor:**
  Bileşen Plasma masaüstünde çizilir. Quickshell duvar kâğıdı katmanı açıkken (`background.wallpaperEnabled`) bileşen onun arkasında kalır, bu yüzden otomatik olarak kapatılır. Kullanmak için duvar kâğıdı ayarlarında duvar kâğıdı motorunu skwd/plasma olarak değiştirin.
- **Özelleştirme:**
  Görselleştiriciyi kabuğun ön ayarları olmadan kullanmak için kabukta kapatın ve bileşeni Plasma’nın bileşen seçicisinden ekleyin. Kabuğun ön ayarını koruyup görünümü değiştirmek için burada Single ya da Double Reverse seçin, ardından bileşeni Plasma’nın düzenleme kipinde düzenleyin (masaüstüne sağ tıklayın, *Plasma Bileşenlerini Düzenle*).

<a id="710-skwd-wall"></a>

### 7.10 skwd-wall

`skwd-wall-v2` hareketli ve video duvar kâğıtlarını işler. O olmadan kabuk kendi duvar kâğıdı motoruna geri döner ve skwd’ye özgü ayarlar (etiketler, süzgeçler, efekt hatları) kullanılamaz. Kurulum otomatiktir; başarısız olursa [liixini/skwd-wall](https://github.com/liixini/skwd-wall) sayfasına bakın.

Kabuk, `skwd-walld` kullanıcı hizmeti etkinken motoru var sayar:

```bash
systemctl --user status skwd-walld
```

Hizmetin ilk kurulumdan sonra kaydolması birden fazla yeniden başlatma gerektirebilir. İşleyiciyi elle çalıştırmak için:

```bash
skwd-wall-v2
```

<a id="8-post-install-issues"></a>

## 8. Kurulum Sonrası Sorunlar

<a id="81-shell-not-visible-after-install"></a>

### 8.1 Kurulumdan Sonra Kabuk Görünmüyor

Kabuk yalnızca **bir sonraki oturum açılışında** çalışır. Özet ekranından sonra kurulum programı şunu sorar: *"Would you like to log out now? (y/N)"*

Oturumu kapatmamayı seçtiyseniz:
1. Oturumu elle kapatın (`Super+Ctrl+Q` ya da KDE menüsü → Çık → Oturumu Kapat)
2. Yeniden oturum açın
3. Kabuk yine görünmüyorsa şunu çalıştırın: `caelestia shell -d`

<a id="82-installer-exited-prematurely-marker-check"></a>

### 8.2 Kurulum Programı Erken Çıktı (İşaretçi Denetimi)

Dıştaki `setup.sh` sarmalayıcısı stderr içinde `[installer] done (success)` satırının görünüp görünmediğini denetler:

| Koşul | Uyarı |
|---|---|
| Çıkış kodu 0 ama işaretçi olmadan geçen süre < 3 saniye | **"INSTALLER EXITED PREMATURELY"** |
| Çıkış kodu 0 ama işaretçi olmadan geçen süre > 3 saniye | **"INSTALLER EXITED UNEXPECTEDLY"** |

<a id="83-confirm_arg-behavior"></a>

### 8.3 CONFIRM_ARG Davranışı

Yapılandırma menüsü `CONFIRM_ARG` değerini `true`/`false` olarak ayarlar. Kurulum programı bunu betik bağlamına göre dönüştürür:
- Bazı betikler `-n "$CONFIRM_ARG"` kullanır (boş değil = otomatik onay)
- Kurulum programı stderr günlüğüne bir `[installer] done (success)` işaretçi satırı yazar ve `setup.sh`, kurulumun başarılı olup olmadığına karar vermek için günlükte bu satırı arar (bkz. `scripts/setup.sh`).

<a id="84-stale-lock-files"></a>

### 8.4 Eskimiş Kilit Dosyaları

Betik **SIGKILL** ile (SIGTERM ile değil) öldürülürse kilit dosyaları kalabilir:

| Kilit Dosyası | Betik |
|---|---|
| `${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/caelestia-$UID/setup.lock` | `setup.sh` |
| `${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/caelestia-$UID/update.lock` | `update.sh` |

**Her zaman düzgün işlenen Ctrl+C (SIGINT) kullanın.** Eskimiş kilitleri kaldırın:
```bash
rm -f "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/caelestia-$UID/setup.lock"
rm -f "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/caelestia-$UID/update.lock"
```

<a id="85-updatesh-fails"></a>

### 8.5 Update.sh Başarısız Oluyor

| Belirti | Neden |
|---|---|
| `git pull` başarısız | İşlenmemiş değişiklikler var. Güncelleyici bunları otomatik olarak saklar (stash), ama çakışmalar kalabilir. |
| Alt modül güncellemesi başarısız | Ağ sorunu ya da GitHub çökmüş. Daha sonra yeniden deneyin. |
| CMake yapılandırması başarısız | Son kurulumdan beri yeni bağımlılıklar eklendi. Hata çıktısına bakın. |

<a id="86-installer-stops-after-a-system-upgrade"></a>

### 8.6 Kurulum Programı Bir Sistem Yükseltmesinden Sonra Duruyor

`00a-system-update.sh` önce sistemi yükseltir, sonraki adımlar ise Caelestia KWin eklentisini
derleyip **zaten çalışan** oturuma yükler. Yükseltme `kwin`, `plasma-workspace`, `libplasma`,
`qt6-base` ya da `qt6-declarative` paketlerini değiştirdiyse çalışan oturum bellekte hâlâ eski
kitaplıkları tutarken diskteki başlık dosyaları yenidir; bu yüzden kurulum programı durur ve
değişen paketleri adlandırır:

```
[ERR]   The upgrade replaced packages the running session still has loaded in memory:
[ERR]   had kwin 6.4.0-1
[ERR]   now kwin 6.4.1-1
```

Bu, bozuk bir kurulum değil, Arch’ın "oturumu kullanmaya devam etmeyin" diye belgelediği kısmi
yükseltme durumudur. Oturumu kapatıp yeniden açın (ya da yeniden başlatın) ve kurulum programını
yeniden çalıştırın: yükseltme zaten uygulanmıştır, bu yüzden hiçbir şey iki kez indirilmez ve kalan
adımlar diskteki dosyalarla uyumlu bir oturumda çalışır.

Soruda **ignore** seçmek yine de devam eder. Bu durumda eklenti derlemesi, yükseltmeyle ilgisizmiş
gibi görünen Wayland ya da ABI hatalarıyla başarısız olabilir.

<a id="87-checksums-on-downloaded-artifacts"></a>

### 8.7 İndirilen Yapıtlarda Sağlama Toplamları

Kurulum programının getirdiği üç yapıt, yanlarında yayımlanan `.sha256` dosyasıyla denetlenir.
Uyuşmazlık her zaman dosyanın kullanılmadığı anlamına gelir. Bir sürüm hiç sağlama toplamı
yayımlamadığında ne olacağı, yapıtın ne için olduğuna bağlıdır:

| Yapıt | Yayımlanmış sağlama toplamı yok | Uyuşmazlıkta |
|---|---|---|
| Önceden derlenmiş kabuk arşivi (`08-build-shell.sh`, `$HOME` üzerine açılır) | Uyarır ve açar | Bunun yerine kabuğu yerelde derler |
| Önceden derlenmiş kurulum programı ikili dosyası (hemen çalıştırılır) | Bunun yerine kurulum programını yerelde derler | Aynı |
| Önceden derlenmiş CAVA SDK (root olarak `/usr` içine açılır) | Uyarır ve açar | Açılmaz; `libcava` bunun yerine depolardan gelir |

Beklenecek iletiler:

| İleti | Anlamı |
|---|---|
| `Prebuilt shell artifacts match the published checksum.` | Normal: önceden derlenmiş arşiv kurulur. |
| `No published checksum for ... - extracting without verification.` | Sürüm, sağlama toplamlarından öncedir. Kurulum devam eder. |
| `No published checksum for the prebuilt installer - compiling locally.` | Sürüm, sağlama toplamlarından öncedir. Kurulum programı bunun yerine kaynaktan derlenir. |
| `No published checksum for ... - unpacking without verification.` | CAVA sürümü sağlama toplamı yayımlamaz. SDK yine de açılır. |
| `No prebuilt shell artifacts published for <tag> (Qt <abi>) - falling back to a local build.` | Sürümde bu Qt özellik sürümü için arşiv yok. Adım bunun yerine yerelde derler. |
| `Checksum mismatch for ...` | İndirme yarım kaldı ya da kurcalandı. O yapıt kullanılmaz. |

Uyuşmazlık üçü için de ölümcül değildir: her birinin ihtiyacını alabileceği başka bir yer vardır ve
hiçbiri bozuk halde kullanılmaz.

CAVA SDK, hâlâ doğrulama olmadan kurulan tek yapıttır. Sürümleri sağlama toplamı yayımlamayan ayrı
bir depodan gelir ve onları reddetmek aynı işi yalnızca `libcava` paketine kaydırırdı. O depoda bir
`<asset>.sha256` yayımlamak, burada hiçbir değişiklik gerektirmeden doğrulamayı açar.

Arşiv ayrıca yalnızca derlendiği revizyon için kullanılır: uzak ucunda duran `main` ya da tam olarak
yayımlanmış etikette olan bir çalışma kopyası (bir sürüme sabitlenmiş güncelleme). Bir dal, eskimiş
bir `main` ya da kendi işlemelerini taşıyan bir çalışma kopyası yerelde derlenir, çünkü arşiv o
ağacı sürümün ağacıyla değiştirirdi. Son sürümünden beri ilerlemiş bir `main` o sürümden ayırt
edilemez; bu yüzden `version.env` dosyasının adlandırdığı sürüm olarak kurulur.

<a id="9-uninstall-issues"></a>

## 9. Kaldırma Sorunları

<a id="91-uninstalling-from-the-shell"></a>

### 9.1 Kabuktan Kaldırma

Ayarlar > Hakkında > Caelestia’yı Kaldır, kaldırma programını bir uçbirimde açar; program orada
kendi onayını ister. Düğme betiği, bir çalışma kopyasının beklendiği yerlerde şu sırayla arar:

1. `$CAELESTIA_DIR/uninstall.sh`
2. `~/caelestia-kde/uninstall.sh`
3. `$(cat ~/.config/quickshell/caelestia/.checkout)/uninstall.sh`
4. `~/.config/caelestia-update/repo/uninstall.sh`
5. `~/.cache/caelestia-update-repo/uninstall.sh`

Üçüncüsü, çalışan kabuğun kurulduğu ve kurulum programının kaydettiği çalışma kopyasıdır.
`~/caelestia-kde` adını taşımayan bir klonun (başka bir yere elle yapılmış bir `git clone`)
buradan yine de kaldırılabilmesini sağlayan budur; bu kayıttan önceki bir kurulum için bir kez
yeniden kurun ya da güncelleyin. `~/caelestia-kde` konumundan sonra denenir, çünkü bir kurulumun
yedekleri oradadır ve kaldırma programı kendi çalışma kopyasının `backups/` dizininden geri yükler.

Paketle kurulumda betik yoktur; bu yüzden satır bunun yerine onu kaldıran komutu gösterir
(`sudo pacman -Rns caelestia-kde` ya da `dnf`/`apt-get` karşılığı).

<a id="92-no-backups-available"></a>

### 9.2 Kullanılabilir Yedek Yok

Yedekler `$BUNDLE_DIR/backups/YYYYMMDD_HHMMSS/` içinde saklanır. Depoyu taşıdıysanız ya da sildiyseniz yedekler de gitmiştir.

<a id="93-konsave-restore-fails"></a>

### 9.3 konsave Geri Yüklemesi Başarısız

`.knsv` arşivi bozuksa ya da konsave kurulamıyorsa:
- Tek tek yapılandırma dosyalarının elle geri yüklenmesine geri dönülür
- `python3 -m venv` başarısız olursa (`python3-venv` eksikse) tema verileri geri yüklenemez

**Bir Caelestia yedeğini geri yüklerken beklenen uyarı:**
> *"The selected backup contains Caelestia configurations. Restoring this backup will NOT revert to a clean KDE desktop!"*

<a id="94-shell-rc-files-not-cleaned"></a>

### 9.4 Kabuk RC Dosyaları Temizlenmiyor

Kaldırma programı, kabuk yapılandırma dosyalarını geri mi yükleyeceğine yoksa kaldıracak mı olduğuna karar vermek için durum dosyaları (`shellrc/bashrc.state` vb.) kullanır. Bunlar eksikse (eski kurulum programı sürümü), yedek bir `sed` temizliği `QML2_IMPORT_PATH` ve `CAELESTIA_LIB_DIR` satırlarını kaldırır.

<a id="95-the-login-shell-is-not-changed-back"></a>

### 9.5 Oturum Açma Kabuğu Geri Değiştirilmiyor

Kurulum programı oturum açma kabuğunu yalnızca öncekini `backups/YYYYMMDD_HHMMSS/previous_shell.txt` içine kaydedebildiğinde `fish` olarak değiştirir. Kaldırma programı da bunu yalnızca aynı dosyayla geri alır. Yedek yoksa kabuğun hiç değiştirildiğine dair bir kayıt da yoktur; bu yüzden kabuk olduğu gibi bırakılır ve çalıştırma şunu bildirir:

> *"No shell backup was recorded, so the login shell (/usr/bin/fish) is left as it is."*

<a id="96-package-removal-leaves-dependencies"></a>

### 9.6 Paket Kaldırma Bağımlılıkları Bırakıyor

Paket kaldırma isteğe bağlıdır. `yay -Rns` / `dnf remove` kullanır ve bunlar şunları kaldırmaz:
- Otomatik olarak çekilen bağımlılıklar (`-s` onları ele almadıkça)
- Tanımlı listelerin dışında kurulmuş paketler
- Kurulumdan önce var olan `base-devel` ya da derleme araçları

<a id="96-legacy-input-group-membership"></a>

### 9.6 Eskiden Kalma input Grubu Üyeliği

`/dev/uinput` kuralı `TAG+="uaccess"` yöntemine geçmeden önceki kurulumlar kullanıcıyı `input`
grubuna ekliyordu. Kurulum programı eski `/etc/udev/rules.d/80-uinput.rules` dosyasını bulduğunda
bu üyeliği kaldırır, kaldırma programı da `sudo gpasswd -d $USER input` çalıştırır. Her iki durumda
da değişiklik bir sonraki oturum açılışında geçerli olur.

<a id="97-what-the-uninstaller-keeps"></a>

### 9.7 Kaldırma Programının Bıraktıkları

Kaldırma programı kurulumu ve son izlerini kaldırır, ama kullanıcının kendisine ait olanları
bırakır:

- `~/.config/caelestia/shell.json`, `keybinds.json` ve `cli.json`: kabuğun ayarları; böylece
  yeniden kurulum onları korur. `stolen-shortcuts.json` ve `stolen-screen-edges.json` kaldırılır:
  bunlar yalnızca çalışan kabuğun işleyebileceği çökme kurtarma verileridir ve kabuk gidince
  aldığı KDE kısayollarını ortada bırakırlar.
- `~/.config/caelestia-update/` ve `~/.cache/caelestia-update-repo`: güncelleyicinin çalışma
  kopyası ve önbelleği. Bunları [10.1](#101-fixing-caelestia-updater-recommended) içindeki komutla
  kendiniz kaldırın.

<a id="10-update-issues"></a>

## 10. Güncelleme Sorunları

<a id="101-fixing-caelestia-updater-recommended"></a>

### 10.1 caelestia Güncelleyicisini Onarma (Önerilen)

Derleme önbelleğini ve güncelleme denetleyicisinin önbelleğini silerek:

```bash
rm -rf ~/.config/caelestia-update/repo ~/.cache/caelestia-update-repo
```

**Not:** Bu, güncelleyicinin depoyu yeniden klonlamasına yol açar; bu da internet hızınıza bağlı olarak zaman alır. Bu yüzden günlükler takılmış gibi görünebilir ya da işlemi yeniden başlatmanızı söyleyebilir; yalnızca bitmesini bekleyin.

<a id="102-using-updatesh"></a>

### 10.2 update.sh Kullanma

En son sürüme güncellemek için klonlanmış depo klasöründe (~/caelestia-kde) `bash update.sh` komutunu çalıştırmanız yeterlidir.

<a id="103-install-latest-version-from-repo"></a>

### 10.3 En Son Sürümü Depodan Kurma

En son kabuğu kurulum programıyla kurmak için şu komutu çalıştırın.
```bash
curl -fsSL https://raw.githubusercontent.com/caelestia-kde/caelestia/main/install.sh | sh
```

- Bilgisayarınızda zaten var olan `~/caelestia-kde` dizini yüzünden hata verirse önce o dizini kaldırın, ardından yukarıdaki komutu çalıştırın. **`backups/` klasörünü bir yere kopyaladığınızdan ve kurulum bittikten sonra buraya geri koyduğunuzdan emin olun.**

<a id="104-the-updates-page-says-it-could-not-check"></a>

### 10.4 Güncellemeler sayfası denetleyemediğini söylüyor

Denetim bir yanıt alamadığında "Güncelsiniz" yerine bir hata bildirir ve son başarılı sonuca
dokunmaz. Bildirimin altındaki durum satırı nedeni adlandırır ve denetimin en son ne zaman
başarılı olduğunu söyler:

```bash
# Is GitHub reachable at all?
git ls-remote --exit-code --heads https://github.com/caelestia-kde/caelestia.git main

# The bare clone the check reads from, and its freshness
git -C ~/.cache/caelestia-update-repo log --oneline -1 main
```

Eskimiş ya da bozuk bir klon, [10.1](#101-fixing-caelestia-updater-recommended) içindeki gibi
silinerek onarılır. Denetim, sayfa bir sonraki açılışta ya da **Yeniden dene** ile hemen yeniden
çalışır.

<a id="105-update-checking-is-off"></a>

### 10.5 Güncelleme denetimi kapalı

Düzenli denetim kapalıyken görev çubuğu göstergesi gizli kalır ve sayfa yalnızca elle yapılan bir
**Denetle** isteğini yanıtlar. Güncellemeler sayfasındaki **Aç** ikisini de geri getirir; aynı
anahtar Paneller → Görev çubuğu → Güncelleme göstergesi altında da bulunur ve denetim kapalıyken
sayfayı sizin için açar.

<a id="11-diagnostic-commands-reference"></a>

## 11. Tanılama Komutları Başvurusu

<a id="system-state-checks"></a>

### Sistem Durumu Denetimleri

```bash
# KWin reconfigure
qdbus6 org.kde.KWin /KWin reconfigure

# Check user services
systemctl --user list-units | grep -E 'caelestia|quickshell'

# Check KWin plugins
kwriteconfig6 --file kwinrc --group Plugins --key list

# Verify QML imports
qml6 -p ~/.config/quickshell/caelestia/shell.qml 2>&1 | head -30
```

<a id="caelestia-specific-diagnostics"></a>

### Caelestia’ya Özgü Tanılama

```bash
# Check if the shell binary was built
ls -la ~/.local/lib/qt6/qml/Caelestia/

# Check installed wallpaper plugin
kpackagetool6 --list -t Plasma/Wallpaper

# Read lock screen config
kreadconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin

# View failed packages log
cat $XDG_CACHE_HOME/caelestia-kde/failed_packages.txt 2>/dev/null

# View installer build log
cat /tmp/caelestia_build.log 2>/dev/null | tail -60

# View installer stderr log
cat /tmp/caelestia_installer_err.log 2>/dev/null
```

<a id="network-diagnostics"></a>

### Ağ Tanılaması

```bash
# Test submodule availability
git ls-remote https://github.com/caelestia-kde/caelestia.git HEAD

# Test AUR access
curl -sI https://aur.archlinux.org/rpc/?v=5\&type=info\&arg[]=quickshell-git | head -5
```

<a id="kde-cache-refresh"></a>

### KDE Önbelleğini Yenileme

```bash
# Rebuild desktop file cache
kbuildsycoca6 --noincremental

# Refresh desktop database
update-desktop-database ~/.local/share/applications/

# Restart Plasma shell (affects current session)
systemctl --user restart plasma-plasmashell
```

<a id="quick-reference-common-fixes"></a>

## Hızlı Başvuru: Yaygın Çözümler

| Sorun | Hızlı Çözüm |
|---|---|
| Kabuk başlamıyor | `quickshell -d -n -p ~/.config/quickshell/caelestia/shell.qml` |
| Kilit ekranı etkin değil | `kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop"` |
| Eskimiş kilit dosyası | `rm -f "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/caelestia-$UID/setup.lock"` |
| Eksik QML modülü | `export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml"` |
| Pencere küçük resimleri yok | `kbuildsycoca6 --noincremental && qdbus6 org.kde.KWin /KWin reconfigure` |
| Git alt modülü hatası | `git submodule update --init --recursive src/dots` |
| Renkler güncellenmiyor | `caelestia scheme set -n dynamic` komutunu çalıştırın ve `plasma-apply-colorscheme --list-schemes` çıktısında Matugen adının geçtiğini denetleyin |
| Kurulum programı derleniyor ama yanıp sönüp çıkıyor | `/tmp/caelestia_installer_err.log` dosyasına bakın |
| Kayıt çalışmıyor | `gpu-screen-recorder` paketinin kurulu olduğunu doğrulayın |
| Ekran görüntüsü çalışmıyor | `spectacle` paketinin kurulu olduğunu doğrulayın |
| Krita/Inkscape kopyala/yapıştırda çöküyor | `systemctl --user stop cliphist.service` çökmeyi durdurur; `wl-clip-persist` aracının `--all-mime-type-regex` süzgeciyle çalışması için Caelestia’yı güncelleyin (bkz. 3.9) |
