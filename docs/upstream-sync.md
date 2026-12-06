# Üst projeyle eşitleme

`shell/` dizini gömülü kabuktur: üst projedeki kabuğun (`caelestia-dots/shell`) bir
çatalı. Bu belge, ikisini eşit tutma sürecini anlatır.

## Amaç

Taşınabilir olan her yerde üst projedeki iyileştirmeleri almak ve KDE uyarlamalarımızı
bunların üstünde tutmak; bunu yaparken yalnızca KDE'ye özgü çalışmayı hiçbir zaman
kaybetmemek. Özelliklerin kaynağı üst projedir; bu depo ise KDE uyarlamasıdır.

## İki dayanak

- `upstream` - `caelestia-dots/shell` deposunu gösteren git uzak deposu. Doğruluğun
  kaynağı.
- `mirror/upstream` - `upstream/main` dalını yansıtan yerel dal. Eşitleme aracının
  karşılaştırdığı anlık görüntü.

## Eşitleme raporu

`python tools/sync-shell.py fetch` iki dayanağı da yeniler.

`python tools/sync-shell.py report`, `shell/` dizinini `upstream/main` ile karşılaştırır
ve her dosyayı dört gruptan birine ayırır:

| grup | anlamı | yapılacak |
| --- | --- | --- |
| in sync | iki tarafta da aynı | hiçbir şey |
| kde-only | yalnızca `shell/` içinde var | eşitleme hiç dokunmaz |
| missing | yalnızca üst projede var | alınmaya aday |
| diverged | iki tarafta da var, farklı | dosya dosya değerlendirilir |

`--full` ayrışan her dosyayı gösterir; varsayılan olarak ilk 60 dosya gösterilir.

## Sürüm öncesi kontrol listesi

Her sürümden önce, temiz bir dalda:

1. `python tools/sync-shell.py fetch`
2. `python tools/sync-shell.py report --full`
3. Eksik her dosya için: alınacak mı, atlanacak mı karar verin.
4. Ayrışan her dosya için: hangi tarafın kazanacağına karar verin. Şunu sorun: bizim
   sürümümüz bir KDE uyarlaması mı, yoksa üst projeye göre eskimiş mi?
5. Seçilen dosyaları `python tools/sync-shell.py bring <yol>...` ile alın.
6. Uyarlayın, derleyin ve test edin. Üst projedeki commit'e atıf yaparak commit'leyin.
7. Depo üst verilerini asla eşitlemeyin: bir özellik gerektirmedikçe `.github`, `nix`,
   `flake.*`, `README.md` ve varlık dosyaları.

## Alma ve uyarlama

`bring`, üst projedeki dosyaları `shell/` içine olduğu gibi kopyalar. Aldıktan sonraki
asıl iş uyarlamadır:

- taşınabilir QML: genellikle yalnızca içe aktarmaları ve sayfa kaydını çözmek.
- Hyprland'e bağlı QML: aynı hizmet arayüzünün arkasına bir KWin ara katmanı eklemek.
- C++: elle taşınır; asla körü körüne alınmaz.

`bring`, yerelde zaten var olan bir dosyanın üzerine `--force` vermediğiniz sürece yazmaz.

## Kurallar

- Yalnızca KDE'ye özgü (kde-only) dosyalar bizimdir. Bir eşitleme bunları silmemeli ya da
  üzerlerine yazmamalıdır.
- C++ eklentisi (`shell/plugin`) bir KDE yeniden yazımıdır; üst projedeki C++ kodunu
  otomatik eşitleme olarak değil, elle yapılan bir taşıma olarak ele alın.
- Hyprland bağımlılığı az sayıda hizmette toplanmıştır; modüllerin tamamını çatallamak
  yerine ara katmanı orada tutun.
