# Kilit ekranı mimarisi

Caelestia kilit ekranının Plasma 6'da nasıl paketlendiği, çizildiği ve kimlik doğruladığı.

![Caelestia kilit ekranı](../../assets/lockscreen-screenshot.png)

## Neden bir Plasma kabuk paketi

Kilit oturumu ve kimlik doğrulama `kscreenlocker_greet` sürecine aittir. Caelestia, iç içe bir bileşik yönetici ya da bir Wayland vekili çalıştırmak yerine bu sürece `~/.local/share/plasma/shells/caelestia.desktop/` konumunda bir `Plasma/Shell` KPackage olarak takılır. `~/.config/plasmashellrc` içindeki `[Shell] ShellPackage=caelestia.desktop`, karşılayıcının hazır kabuk yerine onu yüklemesini sağlar.

Karşılayıcı, KWin'in bileşik yöneticisinin içinde QtQuick ile çizilir; bu yüzden kilit ekranı, kendisiyle ekran arasında fazladan bir süreç olmayan bileşik bir yüzeydir.

## Kimlik doğrulama

`authenticator`, KDE'nin ScreenLocker arka ucudur. Karşılayıcı parola, ek süre kilidi ve parmak izi işlemleri için doğrudan onunla konuşur.

Arka uç, parola yanıtlayana kadar tek bir istemi açık tutar. kscreenlocker 6.8'deki PAM yeniden düzenlemesinden bu yana, o istem canlıyken yapılan ikinci bir `startAuthenticating()` çağrısı başarısız bir giriş sayılır. [`AuthHandler.qml`](../../src/kde/shells/caelestia.desktop/contents/lockscreen/components/AuthHandler.qml), `promptPending` değerini izler ve bir istem (yankısız ya da yankılı) beklerken kimlik doğrulamayı asla yeniden başlatmaz. Nabız ve tuşa basma yolları yalnızca canlı bir konuşma yokken konuşma başlatır; eşleşmeyen bir tarama da parola istemini sonlandırmak yerine onun yanında çalışır.

Ne `busy` ne de istem dizeleri `promptPending` yerine geçebilir: bir istem beklerken `busy` false olur; `prompt` ve `promptForSecret` konuşma bittikten sonra son değerlerini korur ve arka uç kimlik doğrulayıcısını sıfırladığında arkalarında bir istem olmadan bir kez daha değişir. `kscreenlocker_greet` bir görünümü yok edip yeniden oluşturduğunda (örneğin bir ekranın bağlantısı kesilip yeniden bağlandığında), paylaşılan `PamAuthenticators` içinde zaten bekleyen bir istem olabilir; bu yüzden `AuthHandler` bağlanırken `state === 1` (`Authenticating`; Plasma 6.6 ve öncesi `ScreenLocker.Authenticators` türünü QML'e kaydetmediği için sayısal olarak karşılaştırılır), `!busy`, `!pamTimeout`, `!inPasswordDelay`, `!unlocked` ve `Boolean(promptForSecret || prompt)` koşullarını denetler ve `state` yeniden `Idle` (`0`) olursa `promptPending` değerini temizler. Sıraya alınmış erken parolalar, `onPromptChanged` / `onPromptForSecretChanged` içinde eşzamanlı olarak değil, `Qt.callLater()` ile gönderilir; çünkü `PamAuthenticator::promptInternal()` bu sinyalleri `m_pendingPrompt = message()` atamasından önce yayar. `stopAuthenticating()` başarılı bir kilit açma için ayrılmıştır; çünkü kscreenlocker 6.8'de iptal etmek PAM işçisini kalıcı olarak sonlandırır ve hiçbir şey onu yeniden başlatmaz.

## Bileşen yapısı

Karşılayıcının kaynağı `src/kde/shells/caelestia.desktop/` altındadır:

```text
src/kde/shells/caelestia.desktop/
├── metadata.json                          # KPackage manifest required by kpackagetool6 / plasmashell.
│                                          # Declares KPackageStructure=Plasma/Shell so the package is
│                                          # recognized as a greeter shell, not a plugin or applet.
└── contents/
    └── lockscreen/
        ├── LockScreen.qml                 # Main shell entry wrapper (exposes `locked` to kscreenlocker)
        ├── LockScreenUi.qml               # Root UI layout, scaling, wallpaper blur, & palette
        ├── components/
        │   ├── ClockWidget.qml            # Stacked hour/minute clock & formatted date
        │   ├── GreetingPill.qml           # Time-based greeting pill with weather/time icon
        │   ├── ProfileAvatar.qml          # ~/.face avatar with M3 pentagon clip and fallback
        │   ├── PasswordPill.qml           # Password input with animated M3 shapes & fingerprint icon
        │   ├── WeatherCard.qml            # Weather forecast, temperatures, and condition icon
        │   ├── CaelestiafetchCard.qml     # System information card with Caelestia logo & palette dots
        │   ├── MediaCard.qml              # MPRIS media player with rounded album art and playback controls
        │   ├── ResourcesCard.qml          # CPU, RAM, and Disk resource meters with live temp badge
        │   ├── NotifDock.qml              # Categorized notification dock with expandable groups
        │   ├── NotifSync.qml              # The dock's live snapshot: polling, clear-all and the game's DND hold
        │   └── ShellCall.qml              # One caelestia-shell-ipc call, stdout only
        └── scripts/
            └── sysinfo.py                 # system info fetch script
```

## Bulanıklık ve yarıçaplar

KWin, süreç dışındaki karşılayıcı pencerelerine bileşik yöneticinin arka plan bulanıklığını uygulamaz. Karşılayıcı bunun yerine süreç içindeki `wallpaper` öğesini `FastBlur` (yarıçap 64) üzerinden geçirir.

Bulanıklaştırılmış duvar kâğıdı, canlı bir `ShaderEffectSource` aracılığıyla kapsayıcıya (`lockBg`) ve yerleşim bölgelerine eşlenir ve `bgRadius` değerini izleyen bir `OpacityMask` ile kırpılır. Kart bileşenleri yarı saydam yüzeyler kullanır (`Qt.rgba(..., 0.55)`).

`bgRadius` 42 pikseldir ve ekran yüksekliğine göre ölçeklenir. `bgMargin` 16 pikseldir; kart köşeleri `bgRadius - bgMargin` kullanır (varsayılanda 26 piksel).

## Açılış

Karşılayıcı ilk karesini kilit isteğinden neredeyse bir saniye sonra gösterir ve oturum o sırada zaten kararmıştır; bu yüzden temanın ilk çizdiği şey, herkesin ilk gördüğü şeydir. O ilk kare bulanık duvar kâğıdıdır, başka bir şey değil: içerik `animSlow` süresince 0.98'den belirerek yerine otururken buğu arka plandan çözülür.

Çözülme, bileşen oluşturulduğu andan başlayan bir zamanlayıcıya değil, çizilen karelere bağlıdır; çünkü ekran hâlâ siyahken başlayan bir zamanlayıcı genellikle ilk kare birleştirilmeden önce dolmuş olur. Açılışın her parçasını yöneten `ready`, ikinci `frameSwapped` olayında ayarlanır; bir karşılayıcı hiç kare bildirmezse kilit ekranını yine de açan bir yedek zamanlayıcı vardır.

Buğu, kartların kullandığı aynı `wallpaperBlur` katmanıdır; buna ek olarak bulanıklığın odak dışı bir duvar kâğıdı gibi değil cam gibi görünmesini sağlayan bir `clSurface` tabakası vardır. `lock.blurWallpaper` açıkken kaplama çözülmek yerine tam opaklıkta kalır ve tabaka eklenmez; böylece bilerek bulanıklaştırılmış bir duvar kâğıdı düz bir bulanıklık olarak kalır.

## Profil resmi

[`ProfileAvatar.qml`](../../src/kde/shells/caelestia.desktop/contents/lockscreen/components/ProfileAvatar.qml) önce `~/.face` dosyasını tercih eder. O yoksa sistemdeki hesap resmine (`kscreenlocker_userImage`), o da yoksa Material Symbols kullanıcı simgesine geri döner.

## Yerleşim

Varsayılan yatay yerleşimdir: hava durumu, Caelestiafetch ve medya solda; saat, profil resmi ve parola alanı ortada; kaynaklar ve bildirim rıhtımı sağda. Dikey yerleşim, ortalanmış tek bir sütuna iner.

## Bildirim eşitleme

Rıhtım, kabuğun kalıcı olarak kaydettiği `notifs.json` dosyasını hiç okumaz. O dosya canlı modelin geciktirilmiş bir kopyasıdır ve onu 3–10 sn geriden izler; bu da kilit ekranının masaüstündeki bildirim sayfasıyla uyuşmamasına yol açıyordu.

Rıhtımın verisi `components/NotifSync.qml` bileşenine aittir. Bildirimler gösterilirken her 2 saniyede bir `notifs list` sorgular ve sayfanın `NotifDock` bileşenine verdiği anlık görüntüyü tutar. Kabuk `{ quiet, items }` ile yanıt verir: kalıcı kaydında kullandığı aynı `toPlainList()` üzerinden canlı listesi ve açılır bildirimlerin sessizde olup olmadığı. Masaüstünde gelen, süresi dolan ya da temizlenen bildirimler birkaç saniye içinde burada da belirir ya da kaybolur.

Tümünü temizle `notifs clear` çalıştırır; böylece masaüstündeki sayfa da onunla birlikte boşalır.

Rahatsız etmeyin kabuğun elinde kalır ve adla tutulur. Dinozor oyunu çalışırken `notifs setDndHold lockGame true` ile bir tutma alır ve sonra bırakır. Tutmalar kullanıcının kendi anahtarından ayrı tutulur; böylece biten bir oyun ne kullanıcının açtığı rahatsız etmeyin kipini ne de bir odak oturumunun tuttuğunu kapatabilir.

Her çağrı, yalnızca stdout döndüren `components/ShellCall.qml` üzerinden geçer. Karşılayıcı kabuğun modellerini göremez ve UTF-8 olmayan bir yerel ayar, Qt'nin uyarısını stdout'ta JSON'un önüne koyuyordu.

## Dağıtım

Karşılayıcı kabuk derlemesi sırasında dağıtılır ([`scripts/08-build-shell.sh`](../../scripts/08-build-shell.sh)). [`scripts/02-packages.sh`](../../scripts/02-packages.sh) yalnızca derlemenin ihtiyaç duyduğu Python araçlarını ve matugen'i kurar.

```bash
# Elle kurulum
mkdir -p ~/.local/share/plasma/shells/
cp -r src/kde/shells/caelestia.desktop ~/.local/share/plasma/shells/
kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop"
```

## Test

Arayüz, oturumu kilitlemeden, engellemeyen bir pencerede test edilebilir:

```bash
QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml" \
    /usr/lib/kscreenlocker_greet --testing --shell caelestia.desktop
```

Bu temayı yükleyen `--shell` seçeneğidir; yalnızca `--testing` yerleşik kilitleyiciyi gösterir. İçe aktarma yolu, `~/.config/plasma-workspace/env/caelestia.sh` dosyasının oturum için dışa aktardığı yoldur: bu dosyayı yüklememiş bir uçbirimden başlatılırsa tema `Caelestia.Services` modülünü bulamaz ve sessizce yerleşik kilitleyiciye geri döner.

[`tests/test_lockscreen_auth_loop.sh`](../../tests/test_lockscreen_auth_loop.sh), gerçek [`AuthHandler.qml`](../../src/kde/shells/caelestia.desktop/contents/lockscreen/components/AuthHandler.qml) dosyasını [`tests/qml/lockscreen_auth/`](../../tests/qml/lockscreen_auth/) içindeki PySide6 düzeneğiyle çalıştırır. Düzenek, kscreenlocker'ın PAM anlamlarıyla `authenticator` yerine geçer: bir istem yanıtlanana kadar açık kalır, eşzamanlı bir `Authenticate()` reddedilir ve bekleyen istem yokken gelen `respond()` yok sayılır. Yalıtılmış test takımında çalışır ve PySide6 kurulu değilse atlanır:

```bash
tests/run-tests.sh --suite isolated test_lockscreen_auth_loop
python3 tests/qml/lockscreen_auth/run.py A B C F G H I J K L D
```

## Kaldırma

Hazır KDE Breeze kilit ekranına dönmek için:

```bash
# Kabuk paketini KDE varsayılanına sıfırla
kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" --delete

# Varsayılan Breeze karşılayıcı temasını geri yükle
kwriteconfig6 --file kscreenlockerrc --group "Greeter" --key "Theme" "org.kde.breeze.desktop"

# İsteğe bağlı: yerel kabuk dosyalarını kaldır
rm -rf ~/.local/share/plasma/shells/caelestia.desktop
```

[`./uninstall.sh`](../../uninstall.sh) de aynısını yapar.
