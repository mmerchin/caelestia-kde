# Adlandırılmış şemalar

`caelestia scheme set -n catppuccin` ve diğerlerinin ardındaki paletler: her ad, çeşni ve kip
için bir dosya; her biri `role hex` çiftleri içerir. Bunlar, kaynağı oldukları ve bakımlarının
yapıldığı üst projedeki Caelestia CLI'dan kopyalanmıştır.

- Kaynak: `https://github.com/caelestia-dots/cli`, yol `src/caelestia/data/schemes`
- Commit: `6b84ee5090ec50f36aa1a53990d57ab0013925a0`
- Alındığı tarih: 2026-09-12
- Lisans: GPL-3.0, bu depoyla aynı

Satır sonları dışında değiştirilmeden kopyalandılar: üst proje bu dosyaları CRLF ile dağıtıyor,
deponun kendi dosya düzeni denetimi ise bunu reddediyor; bu yüzden LF'ye çevrildiler. İçerik
değişmedi; bu, her dosyanın satır başı karakterleri ayıklanmış üst proje kopyasıyla özetleri
alınıp karşılaştırılarak doğrulandı.

Bunları burada düzenlemeyin. Üst projeye aittirler ve yapılan bir düzenleme sessiz bir
ayrışmaya dönüşür; bunun yerine yenileyin.

    git clone --depth 1 https://github.com/caelestia-dots/cli /tmp/caelestia-cli
    # copy src/caelestia/data/schemes over this directory, then normalize the line
    # endings and update the commit above

## Biçim

Her satırda bir `role hex` çifti; onaltılık rakamlar `#` olmadan yazılır. Bugün dağıtılan
dosyalarda 110 anahtar var: bu uyarlamanın kullandığı büyük-küçük harf düzeninde Material You
rolleri (`surface_container` değil `surfaceContainer`), `term0` ile `term15` arasındaki 16 uçbirim
rengi, Catppuccin adları, KDE tarafının kullandığı `k` renkleri ve üç eşlikçisiyle `success`.

Bu dizinin var olma nedeni de bu harf düzenidir. `shell/services/Colours.qml` ve `src/matugen`
içindeki şema şablonu bu düzeni kullanır; böylece adlandırılmış bir şema doğrudan dosyadan
okunabilir, üretilen şemanın ise matugen'in adlarından çevrilmesi gerekir. Bu eşleme tekrar
yazılmak yerine şablondan okunur; böylece oraya eklenen bir rol, bu dosyaların da taşıyabileceği
bir rol olur.

Her adın her çeşnisi, her çeşninin de iki kipi birden yoktur. `caelestia scheme list` ve komutun
kendi kip geri dönüşü, başarısız olmak yerine bir çeşninin gerçekte sahip olduğu kipi bildirir.

## Kim okur

`src/bin/caelestia-color` içindeki `caelestia scheme list`, `scheme get` ve `scheme set`; bu
araç kabukla birlikte kurulur. Adlandırılmış bir şemanın yayılımını da besler: dosya, matugen'in
ihtiyaç duyduğu işleme verisine çevrilir; böylece GTK, Qt, uçbirimler ve geri kalanı, üretilmiş
bir paletten olduğu gibi adlandırılmış bir paletten de temalanır.

`src/bin/caelestia-color` bu dizini `$CAELESTIA_DATA_DIR`, `$CAELESTIA_LIB_DIR` ve
`/usr/share/caelestia` altında arar. `scripts/08-build-shell.sh` onu bunlardan ilkine kurar.
