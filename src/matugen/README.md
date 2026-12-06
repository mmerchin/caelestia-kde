# Renk hattı olarak matugen

`caelestia wallpaper` ve `caelestia scheme` komutlarının ne çalıştırdığı ve paletin, renklerini bir dosyadan alan uygulamalara nasıl ulaştığı. Arkasındaki çalışma [Owning the color pipeline](../../docs/wayfinder/parity/tickets/owning-the-color-pipeline.md) iş kaydındadır.

`scheme.json.tmpl`, kabuğun okuduğu palettir. `templates/`, tema yayılımını tutar; [matugen-themes](https://github.com/InioX/matugen-themes) deposundan alınmıştır ve kaynak bilgisi `templates/README.md` içindedir. Burada yapılandırma dosyası yoktur: `src/bin/caelestia-color` her çalıştırmada bir tane yazar, çünkü hangi hedeflerin açık olduğu kullanıcının ayarıdır ve matugen her çağrıda bir yapılandırma alır.

## Neden matugen

Bir görselden ya da tek bir renkten, üst projenin `python-materialyoucolor` kitaplığının uyguladığı belirtimin aynısıyla Material You paletleri üretir ve dosyaları bir şablon motoruyla yazar. Bu hem üretimi hem de şablonlar yazıldığında uçbirimlere, GTK'ye, Qt'ye ve geri kalanına tema yayılımını karşılar; bugün bu iş üst projenin CLI'ındaki `theme.py` içinde yapılıyor.

Arch'ın `extra` deposunda paketlenmiştir ve GPL-2.0-or-later lisanslıdır; bu da bizim GPL-3.0-or-later lisansımızla birleşebilir. Bunun yerine üst projenin CLI'ını taşımak, bu paketi `GPL-3.0-only` olmaya zorlardı.

## Bu şablonun tutturması gereken sözleşme

`shell/services/Colours.qml`, `$XDG_STATE_HOME/caelestia/scheme.json` dosyasını okur:

- `name`, `flavour`, `mode` ve `variant` düz dizelerdir, okunurken baştaki ve sondaki boşluklar kırpılır;
- `intensity`, paletin işlendiği doygunluktur, bir sayıdır. Yoksa 1 olarak okunur, bu da matugen'in ürettiğidir; böylece bu ayar var olmadan önce yazılmış bir şema görünüm değişikliğine yol açmaz;
- `colours` rolleri tutar. Her anahtar QML tarafında `m3<Key>` olur, yani dosya `m3primary` değil `primary` taşır. `term` ile başlayan anahtarlar olduğu gibi kullanılır; `term0` ile `term15` arası böyle gelir;
- bir değer yalnızca onaltılık rakamlardır. `#` işaretini `Colours.qml` kendisi ekler; şablonun `hex` değil `hex_stripped` istemesinin nedeni budur;
- bulunmayan bir anahtar, kabuğun yerleşik varsayılanını yerinde bırakır; böylece şablon tek seferde eksiksiz gelmek yerine büyüyebilir.

## Arch'ta, matugen 4.2.0 ile doğrulandı

CachyOS sanal makinesinde gerçek bir duvar kâğıdına karşı uçtan uca, hatasız işlendi:

- rol anahtar sözcükleri snake_case'tir ve 50 tanedir. Bu şablon 49'unu kullanır ve her biri işlenir;
- `{{ colors.<role>.default.hex_stripped }}`, kabuğun istediği gibi `#` olmadan onaltılık değer verir. İşlenen dosyadaki her değer tam altı karakterdir;
- `{{ mode }}`, `light` ya da `dark` olarak işlenir; böylece kip komuttan değil matugen'den gelir;
- `{{ base16.base00.default.hex_stripped }}` ile `base0f` arası 16 `term` rengini işler; böylece uçbirimler aynı çalıştırmadan beslenir;
- `--import-json-string '{"name":"dynamic","flavour":"default","variant":"tonalspot"}'`, `{{ name }}`, `{{ flavour }}` ve `{{ variant }}` değerlerinin çözülmesini sağlar. Üst veriyi komut, renkleri matugen sağlar;
- işlenen dosya ayrıştırılabilir ve 65 renk anahtarı taşır: 49 rol ve 16 uçbirim rengi.

Çalıştırmanın zorunlu kıldığı bir düzeltme: kabuğun tanımladığı beş `*_paletteKeyColor` rolü
matugen'in rol listesinde yoktur, bu yüzden şablon bunları atlar. Burada ilk yazılan gerekçe - onları
hiçbir şeyin okumadığı - yanlıştı: kabuğun yüklediği palet yöneticisi `m3primary_paletteKeyColor`
değerini okur. Artık işlemeden sonra ekleniyorlar; aşağıdaki bölüm bunu anlatır.

## Varyantı duvar kâğıdı seçer

Bir şema türeten her komut - `wallpaper -f`, `wallpaper -p` ve `scheme set -n dynamic` -
`--no-smart` aksini söylemedikçe hangi kipi ve varyantı kullanacağını alan alan duvar kâğıdına
sorar: komut satırında verilen bir kip ya da varyant çağıranındır, duvar kâğıdının seçeceği bir şey
değildir. Ayarın kendisi kabuğa aittir ve kabuk bunu `--no-smart` olarak bildirir; komut bunun için
hiçbir yapılandırma okumaz, dolayısıyla bir şey söylemeyen çağıran duvar kâğıdının seçimini alır.
Kip, matugen'in kendi `--mode smart` seçeneğidir; işleme sırasında açık ya da koyu olarak çözülür
ve işlenen dosyadan geri okunur, yani gerçekten geçerli olan odur.

Varyant bu şekilde yapılamaz. matugen'in `scheme-smart` seçeneği bu seçimi de yapar, ama hangi
şema türünü kullandığını söylemez; varyant ise scheme.json'a yazılır ve paleti adlandırmak için
kabuk tarafından okunur. Bu yüzden komut duvar kâğıdını üst projenin kullandığı aynı renklilik
formülüyle ölçer - Hasler ve Süsstrunk'un formülü, görsel en yakın komşu süzgeciyle 128x128'e
küçültülerek uygulanır; bu, üst projenin ölçtüğü küçük resimdir - ve matugen'e somut bir tür verir.
10'un altı neutral, 20'nin altı content, üstü tonal spot olur. Kod çözmeyi ffmpeg yapar, çünkü bu
uyarlama video duvar kâğıtları için ona zaten ihtiyaç duyuyor.

Üst projenin kendi uygulamasıyla aynı altı duvar kâğıdı üzerinde karşılaştırıldı: her biri aynı
varyantı seçti ve palet, şemanın kayıtlı olduğu türün doğrudan işlenmesiyle eşleşiyor. ffmpeg
yoksa ölçülecek bir şey olmaz; bu durumda seçimi matugen yapar ve ad bir tahmindir; komut bu
olduğunda bunu söyler.

## Komutun bağladıkları

Üretilen yapılandırma, etkin her hedef için bir `[templates.*]` bloğu taşır ve hangi şablonun
nereye yazdığını söyleyen tabloyu `caelestia-color` tutar. Bir hedef, kurulum programının zaten
yazdığı `~/.config/caelestia/cli.json` dosyasındaki bir anahtarla etkinleştirilir:

| Anahtar | Yazdığı |
| --- | --- |
| `theme.enableKde` | `~/.local/share/color-schemes/Matugen.colors` |
| `theme.enableKvantum` | `~/.config/Kvantum/matugen/matugen.kvconfig` ve `.svg`, ayrıca o temayı seçer |
| `theme.enableKonsole` | `~/.local/share/konsole/Matugen.colorscheme`, ayrıca profilleri ona yönlendirir |
| `theme.enableQt` | `~/.config/qt5ct/colors/matugen.conf`, qt6ct için de aynısı |
| `theme.enableGtk` | `~/.config/gtk-3.0/colors.css`, `~/.config/gtk-4.0/colors.css` |
| `theme.enableTerm` | `~/.cache/caelestia/terminal-sequences`, ardından kabuk çalıştıran her pty |
| `theme.enableBtop` | `~/.config/btop/themes/matugen.theme` |
| `theme.enableCava` | `~/.config/cava/themes/matugen` |
| `theme.enableDiscord` | iki Vesktop teması |
| `theme.enableSpicetify` | `~/.config/spicetify/Themes/Sleek/color.ini` |
| `theme.enableZed` | `~/.config/zed/themes/matugen.json` |
| `theme.enableFuzzel`, `enableRofi`, `enableFoot`, `enableKitty` | kendi renk dosyaları |
| `theme.enableVscode` | `~/.cache/matugen/vscode-colors` ve onun `.json` dosyası |
| `theme.enableStarship` | `~/.config/starship.toml`, istenmedikçe kapalı |

Üst projenin tanımladığı anahtarlar, bulunmayan bir anahtarın açık anlamına gelmesi de dahil,
üst projedeki anlamlarını korur; geri kalanlar bizimdir ve `enableStarship` ile Papirus dışında
aynı şekilde varsayılanlanır. Uygulama kurulu olmadığı için bugün hiçbir şey yazmayan bir hedef
yine de yazılır; üst proje de böyle yapıyordu ve bunun bedeli zaten var olan bir dizinde bir
dosyadır.

İki şey şablon olamaz. Uçbirim dizileri yalnızca kabuk çalıştıran pty'lere gider: ön plandaki
süreci başka bir şey olan bir pty'ye kaçış dizileri yazmak, onları o programa girdi olarak verir.
Bu koruma eskiden üst projenin CLI'ındaki `theme.py` dosyasını yerinde yamalayan
`scripts/09-system-tweaks.sh` içindeydi; artık `caelestia-color`'ın bir parçası ve yama adımı
kaldırıldı. Spicetify kuruluysa temasını yeniden okuması söylenir.

## Paleti uygulamak

Diskteki bir dosya tema değildir. KDE bir renk şemasını ancak kendisine uygulandığında okur; bu
yüzden komut her değişiklikten sonra onu uygular ve artık bunu yapan tek şey odur:

- Plasma, `plasma-apply-colorscheme` aracılığıyla. Bu araç, verilen ad zaten geçerli olandıysa
"already set" yazar ve hiçbir şey yapmaz; bu yüzden palet iki ad altında yazılır ve hangisi geçerli
değilse o adla uygulanır: `Matugen` ve `Matugen Alt`, ikisi de az önce üretilen paleti taşır. Bu
çift, bir değişikliğin ad değişikliği gibi görünmesini sağlar; Sistem Ayarları'nın iki Material You
girdisi listelemesinin nedeni de budur.
- Konsole, girdi başına `R,G,B` biçiminde kendine ait bir şema okur. matugen'in bu biçim için
şablonu yoktur; bu yüzden komut onu paletten işler ve var olan profilleri ona yönlendirir.
- Kvantum, yayılımın az önce yazdığı `matugen` temasını `~/.config/Kvantum/kvantum.kvconfig`
içinde seçerek. Seçmek eş güçlüdür (tekrar etmek sonucu değiştirmez) ve temiz bir kurulumun,
yapılandırma dosyalarının getirdiği tema yerine üretilen temayı seçmesi de bu yolla olur.

Bunun bir parçası olarak `kdeglobals` içindeki vurgu rengi kaldırılır. Plasma odak, bağlantı ve
seçim renklerini, az önce kendisine verilen şemanın üstüne, bu renkten yeniden yazar; bu da paletin
bir kısmını sessizce başka bir zamanda seçilmiş bir renkle değiştirirdi. Vurguyu bunun yerine şema
taşır.

Kurulum programının kaydettiği iki kanca, üst projenin onlara verdiği ortamla çalışmaya devam eder:
her renk değişikliğinden sonra `SCHEME_NAME`, `SCHEME_FLAVOUR`, `SCHEME_MODE`, `SCHEME_VARIANT` ve
`SCHEME_COLOURS` ile `theme.postHook`; her `wallpaper -f` sonrasında ise bunlara ek olarak
`WALLPAPER_PATH` ve `THUMBNAIL_PATH` ile `wallpaper.postHook`. Bu uyarlama duvar kâğıdını
küçültmez; bu yüzden üst projenin 128 piksellik bir küçük resim verdiği yerde `THUMBNAIL_PATH`
duvar kâğıdının kendisidir.

`~/.config/caelestia/templates/` de aynı şekilde `$XDG_STATE_HOME/caelestia/theme/` içine işlenir.
Bu dosyalar matugen'in değil üst projenin `{{ role.hex }}` sözdizimiyle yazılmıştır; bu yüzden bir
şablonla değil komutla işlenirler: kurulum programının kaydettiği SDDM teması bunlardan biridir ve
karşılayıcı sonucu okur.

## Palet farklı görünecek

2026-09-12'de telafi edilmek yerine kabul edildi. Aynı duvar kâğıdı ve aynı şema türüyle, matugen'in
yüzeyleri mevcut hattınkinden daha açık, vurguları ise daha parlak ve daha doygun çıkıyor: arka plan
`0b0f11` yerine `101417`, birincil renk `a6cbe6` yerine `92cef5`. matugen belirtime uyar; CLI ise
sonucunu sonradan işler.

Bu ayarlamayı yeniden üretmek de, bu rolleri matugen'in süzgeçleriyle şablonun içinde geri ayarlamak
da düşünüldü ve reddedildi: ikisi de bizi başkasının sonradan işlemesinin tersine mühendislikle
çıkarılmış bir dönüşümünün bakımını yapmak zorunda bırakır. Değişiklik yayımlandığında sürüm notları
bunu belirtir.

Reddedilmeyen şey, aynı dönüşümün kullanıcının kendi elinde olmasıdır; çünkü 2024 belirtimi canlı
(vibrant) varyanttan renk yoğunluğunu çıkardı ve onu seçenler bunu fark etti (sorun #791).
`caelestia scheme set -i`, bir işlemenin ürettiği paletin doygunluğunu ölçekler; bu, tonu olduğu
gibi bırakarak renk yoğunluğunu değiştirmektir ve aralığı 0 ile 2 arasıdır: 0, zaten sahip olduğu
tonlarda gri bir palet bırakır, 1 bayt bayt matugen'in kendi çıktısıdır, 2 ise vurgular tek bir
renk tonuna yassılmadan önce gidebilecekleri en uç noktadır. Varsayılan olarak kapalıdır; böylece
temiz bir kurulumun aldığı palet, yukarıda kabul edilen palettir.

CLI'ın yapılandırmasında değil, `scheme.json` içinde varyantın yanında yaşar; çünkü her yeniden
türetme - `wallpaper -f`, oturum açılışındaki yeniden tohumlama, giriş ekranının kendi
`scheme set` çağrısı - geçerli şemayı okuyarak başlar; böylece çarpan onunla birlikte taşınır ve bu
çağıranların hiçbirinin onu bilmesi gerekmez. `shell/services/Colours.qml` onu aynı dosyadan okur;
Nexus'un Gelişmiş Renkler sayfasındaki kaydırıcı da buna bağlıdır; bu sayfa kaydırıcı sürüklenirken
değil, bırakıldığında yeniden işler. Adlandırılmış bir şema çarpanı kaydeder ama ölçeklenmez: onun
dosyası paletin kendisidir.

Ölçeklemenin bedeli ikinci bir işlemedir. matugen yayılımı kendi paletinden yazar ve bu, yoğunluğun
istediği palet değildir; bu yüzden varsayılan dışındaki her yoğunlukta palet bir kez işlenir,
ölçeklenir ve yayılımı yazan ikinci bir çalıştırma için matugen'e veri olarak geri verilir -
adlandırılmış bir şemanın beslendiği gibi. Bu olmasaydı kabuk kullanıcının yoğunluğunda temalanırken
uçbirimler, GTK, Qt ve Plasma'ya uygulanan şema matugen'inkinde kalırdı. Biri kaydırıcıyı oynatana
kadar her kurulumun kullandığı varsayılan yoğunlukta tek geçiş hâlâ her şeyi yapar.

## Hâlâ açık olanlar

- Papirus klasör simgeleri temalanmıyor. Şablonun bir `colors_to_compare` listesine ve bir `compare_to` değerine ihtiyacı var, klasörleri renklendirmek de sudo gerektiriyor; bunun için bir çözüm olana kadar dışarıda kalıyor.
- `enableStarship` varsayılan olarak kapalı: şablon bütün bir `starship.toml` işler ve bu, kullanıcının sahip olduğu bir dosyanın yerine geçer. Yazılmasını istiyorsanız `cli.json` içinden açın.
- Dinamik bir şema için `hard` çeşnisi kabul edilir ve yok sayılır. Üst projenin hattında yüzeyleri koyulaştırıyordu; matugen'de karşılığı yok.
- Chromium ailesi ilke dosyaları, nvtop, htop, Warp ve Pandora üst projenin CLI'ı tarafından temalanıyordu; burada şablonları yok. Hyprland, bir KDE uyarlamasının parçası değil.
- Bunun yerini aldığı hatta göre palet farkı ölçüldü ve kabul edildi; iş kaydında belgelendi.

## matugen'in adlandıramadığı roller

Üretilen bir şema yalnızca bir işlemenin ürettiğinden ibaret değildir. Dört rol ailesi burada bir
şey tarafından okunur ve matugen'de anahtar sözcüğü yoktur; bu yüzden komut onları işlemeden sonra
ekler:

- beş palet anahtar rengi, `primary_paletteKeyColor` ve dört eşlikçisi. Material palet anahtar
  rengi, paletinin 50 tonudur; matugen paletleri `--json` ile yazdırır ama bir şablon tek bir tonu
  adıyla isteyemez - tonlar sayıyla anahtarlanır ve şablon dili indeks almaz. Bu yüzden
  `palettes.json.tmpl` hepsini döker ve komut her birinden 50 tonunu seçer. Bunlar göründüğünden
  daha önemlidir: `shell/services/Colours.qml`, yüklenen paletten `m3primary_paletteKeyColor`
  değerini okur ve karşılayıcının şablonu da onu okur;
- `success`, `onSuccess`, `successContainer` ve `onSuccessContainer`; bunları bildirim baloncukları,
  hava durumu ve palet yöneticisi okur. Üst proje bunları türetmek yerine elle seçti ve burada da
  onun değerleri kullanılır; böylece üretilen bir şema ile dağıtılan bir şema başarının neye
  benzediği konusunda uyuşur;
- karşılayıcının şablonunun istediği `text`. Yüzey üzerindedir ve bir Catppuccin adı taşır.

Üst projenin diğer ek rolleri kasıtlı olarak taşınmaz, çünkü bu depoda onları okuyan hiçbir şey
yok: `k` renkleri, `text` dışındaki Catppuccin adları ve `Dim` varyantları. Yalnızca üst projenin
dosyasına uymak için var olan bir rol, kimse için bakımı yapılan bir sayı satırı olurdu.

Adlandırılmış bir şemanın bunların hiçbirine ihtiyacı yoktur: dosyası zaten aralarında `success`
ve `text` de olan 110 rol taşır ve olduğu gibi yazılır.

## Denemek

`caelestia-color` ürettiği yapılandırmayı yerinde bırakır; bir hedef değişmediğinde okunacak şey odur:

    $XDG_STATE_HOME/caelestia/matugen/config.toml

Onu elle matugen'e vermek, hiçbir şeye dokunmadan aynı paleti işler:

    matugen image /path/to/wallpaper.jpg --config ~/.local/state/caelestia/matugen/config.toml \
        --source-color-index 0 --mode dark --type scheme-tonal-spot --dry-run

`--dry-run` işlenen dosyaları yazmak yerine ekrana basar. `--source-color-index` seçeneğini vermezseniz matugen hangi rengin kullanılacağını sorar; bunun için bir uçbirim gerekir.
