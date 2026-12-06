# Caelestia'ya katkıda bulunmak

Burada olmanıza sevindik! Bu kılavuz, katkıya başlamak için gereken her şeyi anlatır.

Bu depo, [caelestia-kde/caelestia](https://github.com/caelestia-kde/caelestia) projesinin
Plasmyr kullanan ve varsayılan olarak Türkçe olan bir çatalıdır. Bu çatala yönelik katkılar,
sorunlar ve sorular [mmerchin/caelestia-kde](https://github.com/mmerchin/caelestia-kde)
deposuna gider.

## Hızlı başlangıç

```bash
git clone https://github.com/mmerchin/caelestia-kde ~/caelestia-kde
cd ~/caelestia-kde
bash scripts/setup.sh  # Tam kurulum - en az bir kez yapın
```

Değişikliklerinizi klonladığınız depoda yapın, test edin (aşağıya bakın), ardından bir PR açın.
Hepsi bu.

## İyi bir PR nasıl olur?

> [!WARNING]
> Bu çatalda yalnızca **main** dalına açılan PR'lar kabul edilir!

- **Her seferinde tek bir şey.** Üç özelliğiniz varsa üç PR gönderin - incelemesi çok daha hızlı olur.
- **Kişisel yapılandırmanızı dışarıda bırakın.** Duvar kâğıdı yolunuzu, özel kısayollarınızı ya da yerel ayarlarınızı eklemeyin.
- **Deneysel özellikler varsayılan olarak kapalı.** Gösterişli ya da az kişiye hitap eden bir şeyse bir yapılandırma anahtarı ekleyin ve varsayılanını `false` yapın.
- **Büyük bir fikriniz mi var? Önce bir sorun açın.** Kabul edemeyeceğimiz bir kodu yazmaktan sizi kurtarır.

## Neyin nerede olduğu

| Alan | Dizin | Teknoloji |
| ------ | ----------- | ------ |
| Kabuk arayüzü (başlatıcı, çubuk, bildirimler vb.) | `shell/` | QML + Quickshell |
| Kilit ekranı karşılayıcısı (Plasma 6 kabuğu) | `src/kde/shells/caelestia.desktop/` | QML + KDE ScreenLocker |
| KWin eklentisi (pencere yönetimi, kısayollar) | `shell/plugin/` | C++ |
| TUI kurulum programı | `installer/tui/` | C++ |
| Kurulum programının teması ve menüleri | `installer/data/theme.json`, `installer/data/menu.json` | JSON |
| Kurulum adımı betikleri | `scripts/` | Bash |
| Kullanıcıya yönelik güncelleme betikleri | `src/bin/` | Bash |

## Geliştirme akışı

### QML / kabuk değişiklikleri için

`~/.config/quickshell/caelestia/` altındaki dosyaları düzenleyin. Kabuğu yeniden başlatın.

```bash
# Kabuğu temiz biçimde yeniden başlat
~/.config/quickshell/caelestia/scripts/restart_shell.sh

# Canlı günlükleri izle
caelestia-shell-ipc log
```

**Düzenleyici kurulumu:**

- QML dil sunucusu desteği için `touch ~/.config/quickshell/caelestia/.qmlls.ini` çalıştırın
- VS Code'da "Qt Qml" eklentisini kurun ve `qmlls` yolunu `/usr/bin/qmlls6` olarak ayarlayın


### C++ eklentisi değişiklikleri için

```bash
bash scripts/08-build-shell.sh   # Eklentileri yeniden derler ve kurar
bash shell/scripts/restart_shell.sh  # Yeni .so dosyasının yüklenmesi için yeniden başlatır
```

Derleme, oturumun kullanılabilir kalması için bir çekirdeği boş bırakır ve düşük öncelikle
çalışır. İş sayısını değiştirmek için `CAELESTIA_BUILD_JOBS` değişkenini ayarlayın.

### Kilit ekranı değişiklikleri için

Kilit ekranı, `src/kde/shells/caelestia.desktop/` altında duran yerel bir KDE Plasma 6 kabuk paketidir.

```bash
# Dosyaları yerel Plasma kabukları dizinine kopyala
mkdir -p ~/.local/share/plasma/shells/
cp -r src/kde/shells/caelestia.desktop ~/.local/share/plasma/shells/

# Kabuk paketini ayarla (henüz ayarlı değilse)
kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop"

# Kilit ekranını oturumu kilitlemeden, etkileşimli bir pencerede güvenle test et
/usr/lib/kscreenlocker_greet --testing
```

### Kurulum programı değişiklikleri için

```bash
cmake -B installer/build -S installer/tui && cmake --build installer/build   # Derle
./installer/build/caelestia-install "$PWD"    # Depo kökünden çalıştır (dikkatli kullanın!)
```

Kurulum programı `installer/data/theme.json` ve `installer/data/menu.json` dosyalarını
paket dizinine göre okur; ilk argüman olarak başka bir dizin vermezseniz bu, çalıştırılabilir
dosyanın kendi dizinidir. Yukarıdaki komutun `$PWD` vermesinin nedeni budur; `setup.sh` ise
ikili dosyayı depo köküne kopyalar, orada argüman gerekmez.

Bir adım eklemek, kaldırmak ya da sırasını değiştirmek `installer/data/tui.version` değerini
artırmayı gerektirir. Adım tablosu TUI ikili dosyasının içine derlenir ve `scripts/setup.sh`
yalnızca bu numaraya bakar: o sürüm için yayımlanmış hazır ikiliyi indirir, yoksa damgası
eşleşen yerel bir ikiliyi yeniden kullanır. İki yol da size değişikliğinizden önce derlenmiş
bir ikili verebilir; o zaman yeni adım temiz bir kurulumda sessizce hiç çalışmaz. Numarayı
artırmak hazır ikili aramasını boşa çıkarır, böylece kurulum programı ağacı derler ve bir
sonraki sürüm eşleşen ikiliyi yayımlar.

### Çeviri değişiklikleri için

```bash
tools/update-translations.sh          # tüm katalogları yenile
tools/update-translations.sh es       # yeni bir katalog başlat (burada İspanyolca)
```

`shell/translations/caelestia_<kod>.ts` dosyasını çevirin, kabuğu yeniden derleyin, ardından
dili Nexus -> Dil ve bölge altından seçin. Ayrıntılı kılavuz için
[Çeviriler](../docs/translations.md) belgesine bakın.

### Eklenti oluşturmak için

Eklenti şablonları ve yönergeleri için üst projenin [plugins](https://github.com/caelestia-kde/plugins) deposuna gidin.

## Kod biçimi (kısa sürüm)

**QML:**

- İşleçlerin çevresinde boşluk: `if(condition){` değil `if (condition) {`
- Erken dönüşü tercih edin: derin iç içe yapı yerine `if (!ok) return;`
- İlgili özellikleri boş satırlarla gruplayın
- İçe aktarma sırası: QtQuick -> Qt -> Quickshell -> Caelestia -> qs.components -> qs.services -> qs.modules
- `python3 shell/scripts/qml-lint-conventions.py` çalıştırın - sorunların çoğunu yakalar

**Kabuk betikleri:**

- En üstte `set -euo pipefail` kullanın
- `[ ]` yerine `[[ ]]` tercih edin
- Değişkenleri tırnak içine alın: `$VAR` değil `"$VAR"`
- Betiklerinizde `shellcheck` çalıştırın

## Güvenlik

- QML'den kabuk komutu çağırırken argümanları dizi olarak verin - dizeleri asla
  birleştirmeyin:

  ```js
  // Good
  Quickshell.execDetached(["bash", "-c", "echo \"$1\"", "--", myVar])
  // Bad
  Quickshell.execDetached(["bash", "-c", "echo " + myVar])
  ```

- Geçici dosyalar için sabit `/tmp/` yolları değil `Paths.runtimeTemp("filename")` kullanın.

## Mimari belgeleri

- [Marka kuralları](../docs/brand.md) - kullanıcıya dönük her değişikliğin uyması gereken ad, renk paleti, logo ve üslup
- [KWin uyarlaması mimarisi](../docs/architecture/kwin_port_architecture.md) - C++ eklentisinin tasarımı ve QML API'leri
- [Kilit ekranı mimarisi](../docs/architecture/lockscreen_architecture.md) - yerel Plasma 6 karşılayıcısının tasarımı ve bileşen yapısı
- [Çeviriler](../docs/translations.md) - i18n hattı ve yeni bir dil ekleme

## Takıldınız mı?

[Bu çatalın GitHub sorunlarında](https://github.com/mmerchin/caelestia-kde/issues) bir sorun açın - yardımcı olmaktan memnuniyet duyarız.
