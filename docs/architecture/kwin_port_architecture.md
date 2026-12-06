# KWin uyarlaması mimarisi

Kabuğun KWin entegrasyonunun arkasındaki C++ eklentisi ve QML'e açtığı API.

![Caelestia kabuğu](../../assets/shell-screenshot.png)

## Eklenti neden var

Uyarlama "sahte Hyprland" katmanıyla başladı: pencere verisini D-Bus üzerinden gönderen bir KWin betiği, onu dinleyen bir Python art alan süreci ve Hyprland biçiminde JSON döndüren taklit bir `hyprctl`. Her pencere işlemi iki süreç sınırını geçiyordu ve kabuk KDE'nin kendi API'sinin çok azını görüyordu.

Ara bir sürüm art alan sürecini bıraktı ve geçici KWin betikleri yüklemek için `qdbus6` komutunu `QProcess` üzerinden çalıştırdı. Bu bir adımı kaldırdı, ama pencere durumu yine D-Bus üzerinden geliyor ve dış süreçlere bağlı kalıyordu.

Bugünkü eklenti KWin ve Wayland ile aynı süreç içinde konuşur:

- `KWinActiveWindowBridge`, `plasma-window-management` Wayland protokolünü `PlasmaWindows` aracılığıyla bağlar. Etkin pencereyi, genel pencere listesini ve pencere durumlarını D-Bus gidiş dönüşleri ya da betik yüklemesi olmadan izler.
- `KWinWorkspaceState`, sanal masaüstü yöneticisini D-Bus üzerinden okur ve dokunmatik yüzey kaydırmalarını bir `QLocalSocket` sunucusu (`caelestia-workspace-tracker`) aracılığıyla izler.
- `GlobalShortcut`, sistem genelindeki tuşları C++'tan `kglobalaccel` ile kaydeder.

## QML API

Aşağıdaki C++ tekilleri QML'e `Caelestia.*` olarak açılır.

### KWinActiveWindowBridge

Plasma Window Management'tan gerçek zamanlı pencere, ekran ve pencere listesi durumu.

Özellikler:

- `activeWindow` (`QVariantMap`): odaktaki pencere. Alanlar: `address` (dize UUID), `title`, `class` (uygulama kimliği), `fullscreen`, `maximized`.
- `activeOutputName` (`QString`): etkin pencerenin bulunduğu çıkış.
- `windowList` (`QVariantList`): tüm pencereler. Her eşlem `address`, `title`, `class`, `floating`, `fullscreen`, `x`, `y`, `width`, `height` taşır.

Yöntemler:

- `focusWindow(address)`
- `closeWindow(address)`
- `minimizeWindow(address)`
- `maximizeWindow(address, horz = true, vert = true)`
- `setMaximized(address, maximized)`
- `setFullscreen(address, fullscreen)`
- `raiseWindow(address)`
- `setWindowProperty(address, property, enable)`: eski durumları açıp kapatır.
- `setWindowDesktop(address, desktopId)`: geçerli masaüstü için `-1`, tümü için `-2`.
- `setActiveOutputName(outputName)`
- `refreshWindows()`: geriye dönük uyumluluk için tutulur.

### KWinWorkspaceState

Sanal masaüstleri ve dokunmatik yüzey kaydırma durumu.

Özellikler:

- `activeId` (`int`): etkin masaüstü, 1'den başlar.
- `workspaces` (`QVariantList`): her eşlem `id` (dize UUID), `name`, `index` (1'den başlar) ve `active` taşır.
- `swipeOffset` (`double`): animasyonlar için, süren bir kaydırmanın kesirli kayması.

Yöntemler:

- `switchTo(id)`: bir UUID, bir kimlik ya da bir ad kabul eder.
- `createWorkspace(name = "")`
- `removeWorkspace(id)`
- `setDesktop(desktopId)`: 1'den başlayan indeks.
- `nextDesktop()` / `previousDesktop()`: uçlarda başa sarar.

### GlobalShortcut

Bir kısayolu `kglobalaccel` aracılığıyla kaydeder.

Özellikler: `name`, `key` (noktalı virgülle ayrılmış çoklu tuş), `description`.
Sinyal: `activated()`.

### KeybindsModel ve GlobalShortcutDispatcher

- `GlobalShortcutDispatcher`, örnekler arasında sinyalleri aktarır ve `stolen-shortcuts.json` ile desteklenen çakışma dizinini (`tuş → okunur etiket`) tutar.
- `KeybindsModel`, varsayılanları yükleyen, `${XDG_CONFIG_HOME:-~/.config}/caelestia/keybinds.json` dosyasındaki geçersiz kılmaları birleştiren ve Nexus kısayol yöneticisini yürüten bir `QAbstractListModel` sınıfıdır.

Devralma, çakışmalar, çökme kurtarma, farka dayalı güncelleme ve Nexus arayüzüyle ilgili tüm ayrıntılar [`shortcut_architecture.md`](shortcut_architecture.md) belgesindedir.

## Kısayollar nasıl yüklenir

`shell/modules/` altındaki `Shortcuts.qml`, yerleşik her kısayolu `shell/components/misc/` içindeki `CustomShortcut` sarmalayıcısıyla tanımlar. Sarmalayıcı başlangıçta ortamı denetler:

- Hyprland'de `Quickshell.Hyprland.GlobalShortcut` yüklenir; bağlamalar `hyprland.conf` dosyasından gelir.
- KWin'de `Caelestia.GlobalShortcut` yüklenir; bu da KDE'nin genel kısayol hizmetine kaydolur.

Yükleme hattı ve geçersiz kılma dosyası için [`shortcut_architecture.md`](shortcut_architecture.md) belgesine bakın.
