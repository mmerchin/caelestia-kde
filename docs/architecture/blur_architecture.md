# Bulanıklaştırma mimarisi

Caelestia'da KWin arka plan bulanıklaştırmasının nasıl çalıştığı ve yeni bir panele nasıl eklendiği.

---

## Genel bakış

Caelestia, KWin'in yerel arka plan bulanıklaştırma efektini kullanır; bu efekt Quickshell'in
`BackgroundEffect.blurRegion` özelliğiyle açılır. Katman kabuğu penceresinin tamamını
bulanıklaştırmak yerine, KWin'in arkasını bulanıklaştırdığı bir **Wayland yüzey bölgeleri**
kümesi kaydeder. Bulanıklık isteyen her panel, ekrandaki dikdörtgenini bu bölgeye kaydetmeli
ve panel hareket ettikçe ya da boyutu değiştikçe onu eşit tutmalıdır.

`BlurMask` (`shell/modules/drawers/blur/` içinde), tek bir panel için bu sorumluluğu üstlenen
bileşendir. `ContentWindow` içindeki bölge ağacında yaşar.

---

## Bileşenler

### `BackgroundEffect.blurRegion` (`ContentWindow.qml`)

Kök `StyledWindow`, `BackgroundEffect.blurRegion` özelliğini birleşik bir `Region` ağacına
ayarlar. KWin'e gönderilen tek Wayland protokol yüzeyi budur. Geri kalan her şey buna
eklenir.

```qml
BackgroundEffect.blurRegion: Region {
    // static baseline + bar strips + border-rounding corners …
    BlurMask { target: bar; … }
    BlurMask { target: panels.launcher; … }
    BlurMask { target: panels.notifications; … }
    …
}
```

### `BlurMask` (`shell/modules/drawers/blur/BlurMask.qml`)

Üç yardımcıyı saran bir `Region` alt türü:

| Yardımcı | Görevi |
|---|---|
| `BlurOffsets` | Panelin ekrandaki dikdörtgenini `blurOffset*` değerlerini, bozma matrisini ve kenar başına yarıçapları (`rTop`, `rBottom`, `rLeft`, `rRight`) hesaba katarak hesaplar |
| `BlurBodies` | `inLeft`, `inRight`, `inTop`, `inBottom` ile sınırlanan ana dikdörtgen artı bölgesini (`bX`, `bY`, `bW`, `bH`) üretir |
| `BlurCorners` | `blurMask` açıkken çeyrek daire yuvarlak köşelere yaklaşan basamaklı yatay dikdörtgen şerit bölgeleri üretir |

**Zorunlu özellikler:**

| Özellik | Kaynak |
|---|---|
| `target` | Arkası bulanıklaştırılacak `Item` (gizliyken `null` yapılır) |
| `contentItem` | `root.contentItem` — katman kabuğunun yüzey öğesi |
| `blurOffsetTop/Bottom/Left/Right` | `root.blurOffset*` — çubuk kenarlığı için kenar başına kırpma |

**İsteğe bağlı özellikler** (varsa `target` üzerinden otomatik alınır):

| Özellik | Varsayılan | Kullanım |
|---|---|---|
| `vAnchor` | `"bottom"` | `"top"`, `"bottom"`, `"both"` ya da `"none"` |
| `hAnchor` | `"right"` | `"left"`, `"right"`, `"both"` ya da `"none"` |
| `offsetScale` | `0` | Panelin içeri kayma animasyonu kaymasının zaten uygulanmış kesri |
| `deformMatrix` | birim matris | Bir `BlobRect` arka plan şeklinin uyguladığı dönüşüm |

> [!NOTE]
> `vAnchor` ve `hAnchor`, hem `target` hem `BlurMask` üzerinde verilmezse `"bottom"` ve `"right"` olur.
> Yuvarlak köşe isteyen yüzen paneller ya da menüler için `vAnchor` ve `hAnchor` değerlerini açıkça `"none"` ya da uygun ek yeri dayanağına ayarlamanız gerekir.

Panel kapalıyken `target: null` ayarlamak önemlidir — bölgeyi sıfıra indirir ve KWin o alanı
bulanıklaştırmayı hemen bırakır.

---

## Yeni bir panele bulanıklık eklemek

### 1. Panel öğesini açın

`BlurMask.target`, ekrandaki sınırlarının arkasını KWin'in bulanıklaştırdığı somut `Item`
olmalıdır. Bu öğe bir bileşenin içindeyse onu bir `readonly property alias` ile açın.

```qml
// MyPanel.qml
Item {
    id: root
    readonly property alias panelItem: card   // ← expose the inner rect

    Rectangle {
        id: card
        // … panel visuals …
    }
}
```

Bu, `Controls.Menu` bileşeninin `backgroundItem` için kullandığı kalıbın aynısıdır.

### 2. `ContentWindow.qml` içine bir `BlurMask` kaydedin

Var olan `BackgroundEffect.blurRegion` bloğunun içine bir girdi ekleyin:

```qml
BlurMask {
    target: myPanel.visible ? myPanel.panelItem : null
    contentItem: root.contentItem
    blurOffsetTop:    root.blurOffsetTop
    blurOffsetBottom: root.blurOffsetBottom
    blurOffsetLeft:   root.blurOffsetLeft
    blurOffsetRight:  root.blurOffsetRight
}
```

- **Bir kenardan kayan yerleşik paneller** için: kenar dayanağını ayarlayın (örneğin solda duran bir kenar çubuğu için `hAnchor: "left"`).
- **Dört köşesi yuvarlak yüzen açılır pencereler / menüler** için (`Controls.Menu` gibi): hedefte `vAnchor: "none"` ve `hAnchor: "none"` ayarlayın (ya da `BlurMask`'e verin).
- **Ek yerli paneller / alt menüler** için: `vAnchor: "none"` ve `hAnchor: opensRight ? "left" : "right"` ayarlayın. Bu, ortak ek yerini düz keserken dış köşeleri yuvarlar.
- Panel bir `BlobRect` arka planı kullanıyorsa (animasyonlu dalga bozmalı şekil panelleri için) `deformMatrix: myPanelBg.deformMatrix` ekleyin.

### 3. Doğrulayın

Değiştirilen dosyalarda `verify_qml_conventions` çalıştırın. Bulanıklık bölgesi derleme
adımı gerekmeden canlı güncellenir.

---

## `vAnchor` / `hAnchor` ve köşe yuvarlama başvurusu

`BlurOffsets` içindeki köşe yarıçapları şöyle belirlenir:

- `rTop`: `(!isIsland && (vAnchor === "top" || vAnchor === "both")) ? 0 : r`
- `rBottom`: `(!isIsland && (vAnchor === "bottom" || vAnchor === "both")) ? 0 : r`
- `rLeft`: `(!isIsland && (hAnchor === "left" || hAnchor === "both")) ? 0 : r`
- `rRight`: `(!isIsland && (hAnchor === "right" || hAnchor === "both")) ? 0 : r`

`BlurCorners` içindeki köşe yarıçapları ardından şöyle hesaplanır:

- Sol üst: `rTL = Math.min(rTop, rLeft)`
- Sağ üst: `rTR = Math.min(rTop, rRight)`
- Sol alt: `rBL = Math.min(rBottom, rLeft)`
- Sağ alt: `rBR = Math.min(rBottom, rRight)`

| Panel türü | `vAnchor` | `hAnchor` | Ortaya çıkan köşe yuvarlaması |
|---|---|---|---|
| Üst çubuk | `"top"` | `"both"` | Üst, sol ve sağ düz; alt köşeler yuvarlak |
| Alt çubuk | `"bottom"` | `"both"` | Alt, sol ve sağ düz; üst köşeler yuvarlak |
| Sol kenar çubuğu | `"both"` | `"left"` | Üst, alt ve sol düz; sağ köşeler yuvarlak |
| Sağ kenar çubuğu | `"both"` | `"right"` | Üst, alt ve sağ düz; sol köşeler yuvarlak |
| Genel bakış (tam ekran) | `"both"` | `"both"` | Dört kenar da düz (yuvarlak köşe yok) |
| Yüzen açılır pencere / menü | `"none"` | `"none"` | Dört köşe de yuvarlak (`rTL`, `rTR`, `rBL`, `rBR` = `r`) |
| Ek yerli alt menü (sağa açılır) | `"none"` | `"left"` | Sol ek yeri düz (`rTL=0, rBL=0`); dış sağ köşeler yuvarlak (`rTR=r, rBR=r`) |
| Ek yerli alt menü (sola açılır) | `"none"` | `"right"` | Sağ ek yeri düz (`rTR=0, rBR=0`); dış sol köşeler yuvarlak (`rTL=r, rBL=r`) |

---

## Yuvarlak bulanıklık maskeleri nasıl çalışır

Wayland protokol yüzeyleri (`wl_region`) yalnızca eksene hizalı dikdörtgen kümelerini kabul eder. Kavisli yüzeylerin arkasında düzgün yuvarlak köşeler elde etmek için `shell/modules/drawers/blur/`, paneli birlikte çalışan iki bileşene ayırır:

1. **`BlurBodies.qml` (çekirdek artı bölgeleri)**:
   Yuvarlak köşe alanlarına taşmadan çekirdek alanı kaplayan, üst üste binen iki merkez dikdörtgen üretir:
   - Yatay artı: `x: bX` ile `bX + bW`, `y: inTop` ile `inBottom` arası
   - Dikey artı: `x: inLeft` ile `inRight`, `y: bY` ile `bY + bH` arası
   Burada `inLeft = bX + rLeft`, `inRight = bX + bW - rRight`, `inTop = bY + rTop` ve `inBottom = bY + bH - rBottom` olur. Bir kenarın yarıçapı `0` olduğunda gövde bölgesi hiç içe çekilmeden o kenara kadar uzanır.

2. **`BlurCorners.qml` (ayrıklaştırılmış çeyrek daire dilimleri)**:
   Etkin yarıçapı sıfır olmayan her köşe için (`rTL`, `rTR`, `rBL`, `rBR`), daire formülü $x = r \cdot \sqrt{1 - (y/r)^2}$ temel alınarak en fazla 100 yatay şerit `Region` öğesi üretir. Etkin şerit dilimi sayısını `blurSettings.blurQuality` belirler.

`GlobalConfig.appearance.blurMask` kapalıyken `BlurMask`, `(tX, tY, tW, tH)` alanını kaplayan tek bir düz sınır dikdörtgenine geri döner.

`GlobalConfig.appearance.islands` açıkken kenar dayanakları `rTop`/`rBottom`/`rLeft`/`rRight` değerlerini sıfıra indirmez; böylece yüzen ada panelleri ekran kenarları boyunca da yuvarlak köşelerini korur.

---

## Yapılandırma korumaları

`BlurMask` ve `BlurCorners`, `GlobalConfig.appearance.blur` ve `GlobalConfig.appearance.blurMask`
ayarlarına kendi içlerinde uyar. `BlurMask` bileşeninizi bir koşulla sarmanız **gerekmez** —
kullanıcı bulanıklığı kapattığında bileşen otomatik olarak sıfır boyutlu bölgeler üretir.

---

## Dosyalar

| Dosya | Rolü |
|---|---|
| [`shell/modules/drawers/ContentWindow.qml`](../../shell/modules/drawers/ContentWindow.qml) | Tüm `BlurMask` girdilerini `BackgroundEffect.blurRegion` içinde barındırır |
| [`shell/modules/drawers/blur/BlurMask.qml`](../../shell/modules/drawers/blur/BlurMask.qml) | Panel başına bulanıklık bölgesi bileşeni |
| [`shell/modules/drawers/blur/BlurOffsets.qml`](../../shell/modules/drawers/blur/BlurOffsets.qml) | Geometri hesabı |
| [`shell/modules/drawers/blur/BlurBodies.qml`](../../shell/modules/drawers/blur/BlurBodies.qml) | Ana dikdörtgen bölge |
| [`shell/modules/drawers/blur/BlurCorners.qml`](../../shell/modules/drawers/blur/BlurCorners.qml) | Yuvarlak köşe maskesi bölgeleri |
