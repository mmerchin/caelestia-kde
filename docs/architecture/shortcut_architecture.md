# Kısayol sistemi mimarisi

Bir tuş dizisinin bir Caelestia eylemine nasıl ulaştığı ve tuş zaten KDE'ye aitse ne olduğu.

## Genel bakış

```text
[ QML UI (Shortcuts.qml, Nexus) ]
              │
              ▼
[ GlobalShortcut (C++ / QML) ]
              │ registers keys & handles conflicts
              ▼
[ GlobalShortcutDispatcher ]  <──  [ KeybindsModel ]
  (tracks stolen keys)             (loads user settings)
```

- `GlobalShortcut` tek bir kısayolu kaydeder.
- `GlobalShortcutDispatcher` çakışma dizinine sahiptir.
- `KeybindsModel` varsayılanları yükler, kullanıcının geçersiz kılmalarını uygular ve Nexus listesini besler.

## GlobalShortcut

`Meta+P` gibi bir tuş dizisini KDE'nin `kglobalaccel` hizmeti aracılığıyla bir eyleme bağlar.

Dizi başka bir KDE uygulamasına aitse (örneğin Spectacle ve `Print`), Caelestia onu geçici olarak devralır. Caelestia kısayolunu değiştirmek ya da kaldırmak, diziyi asıl sahibi olan uygulamaya geri verir.

## GlobalShortcutDispatcher

Tekil (singleton) bir eşgüdümcü. Şu anda hangi tuşların başka uygulamalardan alındığını izler, bu durumu arayüze açar ve bir tuşu almadan önce kurtarma kaydını yazar.

## KeybindsModel

Varsayılanları `keybindsdefaults.hpp` dosyasından yükler, `${XDG_CONFIG_HOME:-~/.config}/caelestia/keybinds.json` dosyasındaki geçersiz kılmaları uygular ve küme değiştiğinde arayüzü günceller.

## Çökme kurtarma

Kabuk çökerse, alınmış bir tuş başka türlü alınmış olarak kalırdı. Her devralma, gerçekleşmeden önce `${XDG_CONFIG_HOME:-~/.config}/caelestia/stolen-shortcuts.json` dosyasına kaydedilir. Normal bir çıkış tuşları geri verir ve dosyayı siler; bir sonraki başlangıçta geride kalmış bir dosya yeniden oynatılır ve kaldırılır.

## Nexus yöneticisi

Kısayollar sayfası kısayolları kategoriye göre gruplar: Kabuk, Uygulamalar, Çalışma Alanları, Ekran Görüntüsü ve Kayıt, Pencere Döşeme. Bir çakışma kırmızı bir nokta gösterir ve tuşu alınan uygulamanın adını verir. Bir kısayol yeniden yakalanabilir ya da varsayılanına sıfırlanabilir.

## Dosyalar

| Dosya | Amaç |
| --- | --- |
| `globalshortcut.hpp` / `.cpp` | Kısayolları bağlar, devralır ve geri verir |
| `keybindsmodel.hpp` / `.cpp` | Kullanıcı ayarları ve arayüzün arkasındaki model |
| `keybindsdefaults.hpp` | Varsayılan tuş birleşimleri |
| `Shortcuts.qml` | Kabuğun kısayollarını tanımladığı yer |
| `keybinds.json` | Kullanıcının geçersiz kılmaları |
| `stolen-shortcuts.json` | Çökme kurtarma kaydı |
