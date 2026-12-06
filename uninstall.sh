#!/usr/bin/env bash

set -uo pipefail
# Character ranges like [a-z] skip letters such as "i" under tr_TR collation; keep them ASCII.
export LC_COLLATE=C

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

LIB_DIR="$BUNDLE_DIR/scripts/lib"

source "$LIB_DIR/log.sh"
source "$LIB_DIR/packages.sh"
source "$LIB_DIR/panels.sh"
source "$LIB_DIR/privileges.sh"
source "$LIB_DIR/kwin-rules.sh"
source "$LIB_DIR/selection.sh"

section() {
    local title="$1"
    echo
    echo "-------------------------------------------------------------"
    echo "  $title"
    echo "-------------------------------------------------------------"
}

# Accepts the English and the Turkish yes; anything else (including empty) is no.
answer_is_yes() {
    case "$1" in
        y|Y|yes|Yes|YES|e|E|evet|Evet|EVET) return 0 ;;
    esac
    case "${1,,}" in
        y|yes|e|evet) return 0 ;;
    esac
    return 1
}

if [[ "$BASE_DISTRO" == "unknown" ]]; then
    echo "Dağıtım algılanamadı. Temel dağıtımı seçin:"
    echo "  1) Arch tabanlı   2) Fedora tabanlı   3) Debian tabanlı   4) Çık"
    read -r -p "Seçim [1-4]: " _dc
    case "$_dc" in
        1) BASE_DISTRO="arch" ;;
        2) BASE_DISTRO="fedora" ;;
        3) BASE_DISTRO="debian" ;;
        *) die "Çıkılıyor." ;;
    esac
fi

cat << 'EOF'
   _____            _           _   _
  / ____|          | |         | | (_)
 | |     __ _  ___ | | ___  ___| |_ _  __ _
 | |    / _` |/ _ \| |/ _ \/ __| __| |/ _` |
 | |___| (_| | (_) | |  __/\__ \ |_| | (_| |
  \_____\__,_|\___/|_|\___||___/\__|_|\__,_|
EOF
echo "+------------------------------------------------------------------+"
echo "|                    CAELESTIA KALDIRMA ARACI                      |"
echo "+------------------------------------------------------------------+"
echo
echo " Bu işlem Caelestia kabuk dosyalarını ve yapılandırmalarını kaldırır."
echo " $BUNDLE_DIR/backups/ içindeki yedekler kaldırma sırasında geri yüklenebilir."
echo

caelestia_prime_sudo || die "sudo yetkileri alınamadı."
trap 'caelestia_stop_sudo_keepalive; true' EXIT

echo
read -r -p "Caelestia'yı kaldırmak istediğinizden emin misiniz? [e/H]: " _confirm
answer_is_yes "$_confirm" || die "Kaldırma iptal edildi."

echo
echo "Kurulan paketler de kaldırılsın mı? Bu işlem foot, btop,"
echo "fastfetch gibi araçları ve diğerlerini kaldırır."
read -r -p "Paketler kaldırılsın mı? [e/H]: " _remove_pkgs
REMOVE_PACKAGES=false
answer_is_yes "$_remove_pkgs" && REMOVE_PACKAGES=true

SELECTED_BACKUP=""
SELECTED_KNSV=""
KONSAVE_BIN=""
THEME_RESTORED_FROM_BACKUP="false"
PREVIOUS_LOOKANDFEEL=""
SHELL_RC_RESTORED="false"

if [[ -d "$BUNDLE_DIR/backups" ]]; then
    mapfile -t backups < <(find "$BUNDLE_DIR/backups" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*_[0-9]*' | sort -r)
    if [[ ${#backups[@]} -gt 0 ]]; then
        echo
        echo "Geri yüklenebilecek yedekler:"
        for i in "${!backups[@]}"; do
            bdir="${backups[$i]}"
            bname="$(basename "$bdir")"
            formatted_date=$(echo "$bname" | sed 's/\([0-9]\{4\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)_\([0-9]\{2\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)/\1-\2-\3 \4:\5:\6/')

            tag=""
            knsv_file="$(find "$bdir" -maxdepth 1 -type f -name '*.knsv' | head -n 1)"
            if [[ -n "$knsv_file" ]]; then
                tag=" [konsave]"
            fi

            if [[ -f "$bdir/previous_shell.txt" ]]; then
                prev_shell="$(cat "$bdir/previous_shell.txt")"
                prev_shell_name="$(basename "$prev_shell")"
                tag="${tag} [Kabuk: ${prev_shell_name}]"
            fi

            echo "  $((i+1))) $formatted_date$tag"
        done
        echo "  0) Hiçbiri (yedekten geri yükleme)"

        while true; do
            read -r -p "Geri yüklenecek yedeği seçin [1]: " _bsel
            _bsel="${_bsel:-1}"
            if [[ "$_bsel" == "0" ]]; then
                SELECTED_BACKUP=""
                break
            elif [[ "$_bsel" =~ ^[0-9]+$ ]] && [[ "$_bsel" -ge 1 ]] && [[ "$_bsel" -le "${#backups[@]}" ]]; then
                SELECTED_BACKUP="${backups[$((_bsel-1))]}"
                SELECTED_KNSV="$(find "$SELECTED_BACKUP" -maxdepth 1 -type f -name '*.knsv' | head -n 1)"

                # A konsave archive restores the KDE profile but is not a clean
                # desktop either, so the warning has to run for both kinds of
                # backup - breaking out early here skipped it whenever a .knsv
                # happened to be present.
                if [[ -f "$SELECTED_BACKUP/.config/quickshell/caelestia/shell.qml" ]]; then
                    echo
                    warn "Seçilen yedek Caelestia yapılandırmaları içeriyor."
                    echo "   Bu yedeği geri yüklemek temiz bir KDE masaüstüne DÖNDÜRMEZ!"
                    echo "    Bunun yerine önceki bir Caelestia durumunu geri yükler."
                    read -r -p "Bu yedeği geri yüklemek istediğinizden emin misiniz? [e/H]: " _cwarn
                    if ! answer_is_yes "$_cwarn"; then
                        echo "  Yedek seçimi iptal edildi. Lütfen yeniden seçin."
                        continue
                    fi
                fi
                break
            else
                echo "Geçersiz seçim."
            fi
        done
    fi
fi

if [[ -n "$SELECTED_BACKUP" ]] && [[ -f "$SELECTED_BACKUP/previous_lookandfeel.txt" ]]; then
    PREVIOUS_LOOKANDFEEL="$(cat "$SELECTED_BACKUP/previous_lookandfeel.txt")"
fi

ensure_konsave() {
    if command -v konsave >/dev/null 2>&1; then
        KONSAVE_BIN="$(command -v konsave)"
        return 0
    fi

    if ! command -v python3 >/dev/null 2>&1; then
        return 1
    fi

    info "KDE profilini geri yüklemek için konsave kuruluyor..."
    KONSAVE_VENV_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/konsave-venv"
    if [[ ! -x "$KONSAVE_VENV_DIR/bin/konsave" ]]; then
        python3 -m venv "$KONSAVE_VENV_DIR" >/dev/null 2>&1 || return 1
        "$KONSAVE_VENV_DIR/bin/python" -m pip install --upgrade pip >/dev/null 2>&1 || true
        "$KONSAVE_VENV_DIR/bin/python" -m pip install --upgrade konsave >/dev/null 2>&1 || return 1
    fi

    KONSAVE_BIN="$KONSAVE_VENV_DIR/bin/konsave"
    [[ -x "$KONSAVE_BIN" ]]
}

restore_or_remove() {
    local name="$1"
    local target="$2"
    local backup_subdir="$3"
    local backup_dir="$SELECTED_BACKUP"
    local backup_path=""

    if [[ -n "$backup_dir" ]] && [[ -e "$backup_dir/$backup_subdir/$name" ]]; then
        backup_path="$backup_dir/$backup_subdir/$name"
    fi

    # A single item the installer owned can be dropped; a whole directory cannot,
    # because these are shared user configs (fish, kitty, thunar) the user keeps
    # editing after install - deleting one because no backup exists destroys work
    # that has nothing to do with Caelestia.
    if [[ -z "$backup_path" && -d "$target" ]]; then
        skip "$name için yedek yok - yerinde bırakıldı (kaldırmak isterseniz $target konumunu elle silin)"
        return 0
    fi

    rm -rf "$target"

    if [[ -n "$backup_path" ]]; then
        if cp -r "$backup_path" "$target"; then
            ok "$name yedekten geri yüklendi"
        else
            warn "$name yedekten geri yüklenemedi - $target artık yok"
        fi
    else
        # No backup and no directory: a file the installer created itself, so
        # there is nothing of the user's to lose.
        skip "$name için yedek yok - geri yüklenmeden kaldırıldı"
    fi
}

section "Adım 0 - Plasma Masaüstünü Geri Getir"

# The shell draws the bar, the panels and the background itself, and this install
# points plasmashell at Caelestia's own shell package, which has no panel of its
# own. Stopping the shell while Plasma still has nothing to show is what left the
# session on a black screen, so the stock shell comes back first and plasmashell is
# restarted to draw it. It runs underneath the shell for the few seconds left, which
# is far less alarming than a desktop with nothing on it.
caelestia_restore_plasma_desktop() {
    local qdbus_bin="$1"

    kwriteconfig6 --file plasmashellrc --group Shell --key ShellPackage --delete 2>/dev/null || true

    if systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1; then
        ok "plasmashell standart Plasma kabuğuyla yeniden başlatıldı"
    elif pgrep -x plasmashell >/dev/null 2>&1; then
        plasmashell --replace >/dev/null 2>&1 &
        ok "plasmashell standart Plasma kabuğuyla yeniden başlatıldı"
    else
        plasmashell >/dev/null 2>&1 &
        ok "plasmashell standart Plasma kabuğuyla başlatıldı"
    fi

    if [[ -z "$qdbus_bin" ]]; then
        skip "qdbus bulunamadı - varsayılan panel denetlenemiyor"
        return 0
    fi

    # The panel layout lives in Plasma's own config, which the install leaves alone,
    # but a profile restored from a backup can come without one. Wait for plasmashell
    # to own its bus name before asking it about panels.
    local i
    for i in {1..20}; do
        "$qdbus_bin" org.kde.plasmashell /PlasmaShell evaluateScript "$(stock_panel_script)" 2>/dev/null && {
            ok "Plasma masaüstünde bir panel olduğu doğrulandı"
            return 0
        }
        sleep 0.5
    done

    warn "Varsayılan panel eklenemedi. Masaüstü boşsa Düzenleme Kipi'nden bir panel ekleyin."
}

if command -v plasmashell >/dev/null 2>&1 &&
   { systemctl --user is-active --quiet plasma-plasmashell.service 2>/dev/null || pgrep -x plasmashell >/dev/null 2>&1; }; then
    caelestia_restore_plasma_desktop "$(command -v qdbus6 || command -v qdbus || true)"
else
    skip "plasmashell çalışmıyor - geri getirilecek bir şey yok"
fi

section "Adım 1 - Hizmetleri Durdur ve Devre Dışı Bırak"

for svc in qs-kwin-bridge cliphist ydotoold kde-material-you-colors; do
    if systemctl --user is-enabled --quiet "${svc}.service" 2>/dev/null ||
       systemctl --user is-active  --quiet "${svc}.service" 2>/dev/null; then
        systemctl --user disable --now "${svc}.service" 2>/dev/null || true
        ok "Kullanıcı hizmeti devre dışı bırakıldı: $svc"
    else
        skip "Kullanıcı hizmeti etkin değil: $svc"
    fi
done

if systemctl --user is-enabled --quiet "caelestia-update-checker.timer" 2>/dev/null ||
   systemctl --user is-active  --quiet "caelestia-update-checker.timer" 2>/dev/null; then
    systemctl --user disable --now "caelestia-update-checker.timer" 2>/dev/null || true
    systemctl --user disable --now "caelestia-update-checker.service" 2>/dev/null || true
    ok "Kullanıcı zamanlayıcısı devre dışı bırakıldı: caelestia-update-checker"
fi

if systemctl is-enabled --quiet keyd 2>/dev/null ||
   systemctl is-active  --quiet keyd 2>/dev/null; then
    caelestia_sudo systemctl disable --now keyd 2>/dev/null || true
    ok "Sistem hizmeti devre dışı bırakıldı: keyd"
else
    skip "keyd etkin değil"
fi

pkill -f "caelestia shell" 2>/dev/null || true
pkill -f "quickshell.*caelestia" 2>/dev/null || true
ok "Çalışan kabuk süreçleri durduruldu"

section "Adım 2 - Hizmet ve Otomatik Başlatma Dosyalarını Kaldır"

USER_SYSTEMD="$HOME/.config/systemd/user"

for svc_file in \
    "$USER_SYSTEMD/qs-kwin-bridge.service" \
    "$USER_SYSTEMD/cliphist.service" \
    "$USER_SYSTEMD/ydotoold.service" \
    "$USER_SYSTEMD/kde-material-you-colors.service" \
    "$USER_SYSTEMD/caelestia-update-checker.service" \
    "$USER_SYSTEMD/caelestia-update-checker.timer"
do
    if [[ -f "$svc_file" ]]; then
        rm -f "$svc_file"
        ok "Kaldırıldı: $svc_file"
    fi
done

systemctl --user disable --now caelestia-shell.service >/dev/null 2>&1 || true
if [[ -f "$USER_SYSTEMD/caelestia-shell.service" ]]; then
    rm -f "$USER_SYSTEMD/caelestia-shell.service"
    ok "Kaldırıldı: caelestia-shell.service"
fi

for link in "$HOME"/.config/systemd/user/*.wants/caelestia-shell.service; do
    [[ -L "$link" ]] || continue
    [[ -e "$link" ]] && continue
    rm -f "$link"
    ok "Birimi kalmamış bir etkinleştirme bağlantısı kaldırıldı: $link"
done

if [[ -f "$HOME/.config/autostart/caelestiashell.desktop" ]]; then
    systemctl --user disable app-caelestiashell@autostart.service >/dev/null 2>&1 || true
    rm -f "$HOME/.config/autostart/caelestiashell.desktop"
    ok "Kullanımdan kalkmış otomatik başlatma girdisi kaldırıldı: caelestiashell.desktop"
fi

systemctl --user daemon-reload 2>/dev/null || true

section "Adım 3 - Kabuk Kurulumunu Kaldır"

if [[ -d "$HOME/.config/quickshell/caelestia" ]]; then
    rm -rf "$HOME/.config/quickshell/caelestia"
    ok "Kaldırıldı: ~/.config/quickshell/caelestia"
fi

if [[ -d "$HOME/.local/lib/caelestia" ]]; then
    rm -rf "$HOME/.local/lib/caelestia"
    ok "Kaldırıldı: ~/.local/lib/caelestia"
fi

for desktop_file in quickshell.desktop org.quickshell.desktop; do
    _df="$HOME/.local/share/applications/$desktop_file"
    if [[ -f "$_df" ]] && grep -qE '^[[:space:]]*X-KDE-Wayland-Interfaces=' "$_df"; then
        rm -f "$_df"
        ok "Kaldırıldı: ~/.local/share/applications/$desktop_file"
    fi
done

for qml_mod in Caelestia M3Shapes; do
    if [[ -d "$HOME/.local/lib/qt6/qml/$qml_mod" ]]; then
        rm -rf "$HOME/.local/lib/qt6/qml/$qml_mod"
        ok "QML modülü kaldırıldı: $qml_mod"
    fi
done

if [[ -d "$HOME/.local/share/caelestia-shell" ]]; then
    rm -rf "$HOME/.local/share/caelestia-shell"
    ok "Eski ~/.local/share/caelestia-shell kaldırıldı"
fi

if [[ -d "$HOME/.local/share/caelestia" ]]; then
    rm -rf "$HOME/.local/share/caelestia"
    ok "Kaldırıldı: ~/.local/share/caelestia"
fi

section "Adım 3b - Kabuk Durumunu Kaldır"

for stolen_file in stolen-shortcuts.json stolen-screen-edges.json; do
    if [[ -f "$HOME/.config/caelestia/$stolen_file" ]]; then
        rm -f "$HOME/.config/caelestia/$stolen_file"
        ok "Arta kalan kurtarma dosyası kaldırıldı: ~/.config/caelestia/$stolen_file"
    fi
done

rm -f "$HOME/.config/caelestia/status_icons_order.txt"

for shell_cache in "$HOME/.cache/Caelestia" "$HOME/.cache/caelestia-shell"; do
    if [[ -d "$shell_cache" ]]; then
        rm -rf "$shell_cache"
        ok "Kaldırıldı: $shell_cache"
    fi
done

if [[ -d "$HOME/.config/Caelestia" ]]; then
    rm -rf "$HOME/.config/Caelestia"
    ok "Eski ~/.config/Caelestia kaldırıldı"
fi

if [[ -d "$HOME/.local/share/plasma/shells/caelestia.desktop" ]]; then
    rm -rf "$HOME/.local/share/plasma/shells/caelestia.desktop"
    ok "Kaldırıldı: ~/.local/share/plasma/shells/caelestia.desktop"
fi

if command -v kpackagetool6 >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Wallpaper -r net.dosowisko.PlasmaApplicationWallpaper >/dev/null 2>&1 || true
fi
if [[ -d "$HOME/.local/share/plasma/wallpapers/net.dosowisko.PlasmaApplicationWallpaper" ]]; then
    rm -rf "$HOME/.local/share/plasma/wallpapers/net.dosowisko.PlasmaApplicationWallpaper"
    ok "Plasma duvar kâğıdı eklentisi kaldırıldı: net.dosowisko.PlasmaApplicationWallpaper"
fi
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/wallpaper-plugin-installed"

section "Adım 4 - Köprü Betiklerini Kaldır"

for source_file in "$BUNDLE_DIR"/src/bin/*; do
    [[ -f "$source_file" ]] || continue
    bin_target="$HOME/.local/bin/$(basename -- "$source_file")"
    if [[ -f "$bin_target" ]]; then
        rm -f "$bin_target"
        ok "Kaldırıldı: $bin_target"
    fi
done

for name in kcolorpicker qs-kwin-bridge.py caelestia-shortcuts caelestia-keyd-run ydotoold-wrapper caelestia-autostart.sh caelestia-cliphist; do
    bin_target="$HOME/.local/bin/$name"
    if [[ -f "$bin_target" ]]; then
        rm -f "$bin_target"
        ok "Kaldırıldı: $bin_target"
    fi
done

if [[ -d "$HOME/.local/share/kwin/scripts/quickshell-kde-bridge" ]]; then
    rm -rf "$HOME/.local/share/kwin/scripts/quickshell-kde-bridge"
    ok "KWin betiği kaldırıldı: quickshell-kde-bridge"
fi

section "Adım 5 - Yapılandırma Dizinlerini Geri Yükle ya da Kaldır"

for cfg in btop fastfetch fish foot kitty micro thunar; do
    if [[ -e "$HOME/.config/$cfg" ]]; then
        restore_or_remove "$cfg" "$HOME/.config/$cfg" ".config"
    fi
done

if [[ -f "$HOME/.config/starship.toml" ]]; then
    restore_or_remove "starship.toml" "$HOME/.config/starship.toml" ".config"
fi

section "Adım 6 - KDE Ayarlarını Geri Al"

kwriteconfig6 --file plasmarc         --group "OSD"              --key "Enabled"            "true"  2>/dev/null || true
kwriteconfig6 --file plasmarc         --group "OSD"              --key "ShowOnActiveScreen"  "true"  2>/dev/null || true
kwriteconfig6 --file kdeglobals       --group "KDE"              --key "OSDEnabled"          "true"  2>/dev/null || true
kwriteconfig6 --file plasmanotifyrc   --group "Notifications"    --key "LoudnessChangedOSD" "true"  2>/dev/null || true
kwriteconfig6 --file powerdevilrc     --group "BrightnessControl"--key "showOSD"            "true"  2>/dev/null || true
kwriteconfig6 --file powerdevilrc     --group "AC"               --key "brightnessosd"       "true"  2>/dev/null || true
kwriteconfig6 --file kmixrc           --group "Global"           --key "ShowOSD"            "true"  2>/dev/null || true
ok "KDE OSD bildirimleri yeniden etkinleştirildi"

if [[ -n "$SELECTED_KNSV" ]]; then
    if ensure_konsave; then
        info "KDE ayarları konsave arşivinden geri yükleniyor..."
        if "$KONSAVE_BIN" -i "$SELECTED_KNSV" >/dev/null 2>&1 && \
           "$KONSAVE_BIN" -a caelestia-preinstall >/dev/null 2>&1; then
            THEME_RESTORED_FROM_BACKUP="true"
            ok "KDE ayarları konsave yedeğinden geri yüklendi."
        else
            warn "konsave geri yüklemesi başarısız oldu, elle geri yükleme yollarına dönülüyor."
            SELECTED_KNSV=""
        fi
    else
        warn "konsave kullanılamıyor, elle geri yükleme yollarına dönülüyor."
        SELECTED_KNSV=""
    fi
fi

if [[ -z "$SELECTED_KNSV" ]]; then
    MANUAL_KDE_RESTORE_COUNT=0
    if [[ -n "$SELECTED_BACKUP" ]]; then
        info "Temel KDE yapılandırma dosyaları yedekten geri yükleniyor..."
        for kde_cfg in \
            kdeglobals ksplashrc plasmarc kwinrc kwinrulesrc kcminputrc \
            plasma-org.kde.plasma.desktop-appletsrc; do
            if [[ -f "$SELECTED_BACKUP/.config/$kde_cfg" ]]; then
                if cp "$SELECTED_BACKUP/.config/$kde_cfg" "$HOME/.config/$kde_cfg"; then
                    ((MANUAL_KDE_RESTORE_COUNT++))
                fi
            fi
        done
        if (( MANUAL_KDE_RESTORE_COUNT > 0 )); then
            THEME_RESTORED_FROM_BACKUP="true"
            ok "$MANUAL_KDE_RESTORE_COUNT temel KDE yapılandırma dosyası yedekten geri yüklendi (varsa duvar kâğıdı ve açılış ekranı dahil)."
        else
            warn "Seçilen yedek beklenen temel KDE yapılandırma dosyalarını içermiyor. Breeze varsayılanlarına dönülüyor."
        fi
    fi

    if [[ "$THEME_RESTORED_FROM_BACKUP" != "true" ]]; then
        info "Tema yedeği bulunamadı. Varsayılan Breeze temasına dönülüyor..."
        kwriteconfig6 --file plasmarc --group "Theme" --key "name" "default"  2>/dev/null || true
        kwriteconfig6 --file kdeglobals --group "KDE"     --key "widgetStyle"  "Breeze" 2>/dev/null || true
        kwriteconfig6 --file kdeglobals --group "General" --key "ColorScheme"  "BreezeLight" 2>/dev/null || true
        # The Plasmyr decoration belongs to the Plasmyr suite, which the uninstaller leaves in
        # place, so it is kept rather than swapped for Breeze.
        if [[ "$(kreadconfig6 --file kwinrc --group "org.kde.kdecoration2" --key "library" 2>/dev/null)" != "org.kde.plasmyr" ]]; then
            kwriteconfig6 --file kwinrc --group "org.kde.kdecoration2" --key "library" "org.kde.breeze" 2>/dev/null || true
            kwriteconfig6 --file kwinrc --group "org.kde.kdecoration2" --key "theme"   "@breeze"        2>/dev/null || true
        fi
        kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme "breeze_cursors" 2>/dev/null || true
        ok "KDE tema ayarları Breeze olarak sıfırlandı."
    fi
fi

if [[ "$THEME_RESTORED_FROM_BACKUP" != "true" ]] && pgrep -x plasmashell >/dev/null 2>&1; then
    _qdbus="$(command -v qdbus6 || command -v qdbus || true)"
    if [[ -n "$_qdbus" ]]; then
        if "$_qdbus" org.kde.plasmashell /PlasmaShell evaluateScript "$(stock_panel_script)" 2>/dev/null; then
            ok "Varsayılan bir alt panel oluşturuldu (yedek yoktu)"
        else
            warn "Varsayılan panel oluşturulamadı. Masaüstü boşsa Düzenleme Kipi'nden bir panel ekleyin."
        fi
    fi
fi

kwriteconfig6 --file kwinrc --group "Plugins" --key "quickshell-kde-bridgeEnabled" "false" 2>/dev/null || true
kwriteconfig6 --file kwinrc --group "Plugins" --key "kwin_workspace_trackerEnabled" "false" 2>/dev/null || true
ok "KWin eklentileri devre dışı bırakıldı: quickshell-kde-bridge, kwin_workspace_tracker"
# Plasmyr is a tiling suite of its own with its own settings, so its plugin stays as the
# user left it. Krohnkite is what older releases installed in its place; it is switched off
# here as before, since nothing installs it any more.
kwriteconfig6 --file kwinrc --group "Plugins" --key "krohnkiteEnabled" "false" 2>/dev/null || true

# The groups and the keys each one writes come from scripts/lib/kwin-rules.sh, the same
# list the installer applies them from. Deleting the action key is what removes a rule: a
# group left with only its match keys is empty as far as KWin is concerned.
for rule_entry in "${CAELESTIA_RULE_KEYS[@]}"; do
    rule_group="${rule_entry%%|*}"
    for rule_key in ${rule_entry#*|}; do
        kwriteconfig6 --file kwinrulesrc --group "$rule_group" --key "$rule_key" --delete 2>/dev/null || true
    done
done

KEPT_RULE_NAMES=()
KEPT_RULE_COUNT=0
while IFS= read -r rule_name; do
    rule_name="${rule_name#"${rule_name%%[![:space:]]*}"}"
    rule_name="${rule_name%"${rule_name##*[![:space:]]}"}"
    [[ -n "$rule_name" ]] || continue
    case " ${CAELESTIA_RULE_GROUPS[*]} " in
        *" $rule_name "*) continue ;;
    esac
    KEPT_RULE_NAMES+=("$rule_name")
    KEPT_RULE_COUNT=$((KEPT_RULE_COUNT + 1))
done <<< "$(kreadconfig6 --file kwinrulesrc --group General --key rules 2>/dev/null | tr ',' '\n' || true)"

if (( KEPT_RULE_COUNT > 0 )); then
    KEPT_RULE_LIST="$(IFS=,; printf '%s' "${KEPT_RULE_NAMES[*]}")"
    kwriteconfig6 --file kwinrulesrc --group General --key rules "$KEPT_RULE_LIST" 2>/dev/null || true
    kwriteconfig6 --file kwinrulesrc --group General --key count "$KEPT_RULE_COUNT" 2>/dev/null || true
else
    kwriteconfig6 --file kwinrulesrc --group General --key rules --delete 2>/dev/null || true
    kwriteconfig6 --file kwinrulesrc --group General --key count --delete 2>/dev/null || true
fi
ok "Caelestia pencere kuralları kwinrulesrc dosyasından kaldırıldı"

kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" --delete 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group "Greeter" --key "Theme" "org.kde.breeze.desktop" 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin "org.kde.image" 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group net.dosowisko.PlasmaApplicationWallpaper --group General --key command --delete 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group net.dosowisko.PlasmaApplicationWallpaper --group General --key fps --delete 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key alwaysShowClock --delete 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key showMediaControls --delete 2>/dev/null || true
ok "Standart KDE kilit ekranı yapılandırması geri yüklendi."

_sync_wallpaper_script=""
for _candidate in \
    "$BUNDLE_DIR/shell/scripts/sync-kde-wallpaper-layout.sh" \
    "$HOME/.config/quickshell/caelestia/scripts/sync-kde-wallpaper-layout.sh"; do
    if [[ -f "$_candidate" ]]; then
        _sync_wallpaper_script="$_candidate"
        break
    fi
done

if [[ -n "$_sync_wallpaper_script" ]]; then
    if bash "$_sync_wallpaper_script" folder >/dev/null 2>&1; then
        ok "KDE masaüstü düzeni Klasör Görünümü'ne çevrildi"
    else
        warn "KDE masaüstü düzeni Klasör Görünümü'ne çevrilemedi"
    fi
fi

if [[ "$THEME_RESTORED_FROM_BACKUP" != "true" ]]; then
    kwriteconfig6 --file kwinrc --group "Desktops" --key "Number" "1" 2>/dev/null || true
    kwriteconfig6 --file kwinrc --group "Desktops" --key "Rows"   "1" 2>/dev/null || true
    for i in $(seq 1 5); do
        kwriteconfig6 --file kwinrc --group "Desktops" --key "Name_$i" "Desktop $i" 2>/dev/null || true
    done
    ok "Masaüstü sayısı 1'e geri döndürüldü"
fi

for i in $(seq 1 5); do
    kwriteconfig6 --file kglobalshortcutsrc --group "kwin" \
        --key "Switch to Desktop $i"  "none,none,Switch to Desktop $i"          2>/dev/null || true
    kwriteconfig6 --file kglobalshortcutsrc --group "kwin" \
        --key "Window to Desktop $i"  "none,none,Move Window to Desktop $i"     2>/dev/null || true
done
ok "Kurulumun çalışma alanı kısayolları kglobalshortcutsrc dosyasından temizlendi"

_bk_dir="$SELECTED_BACKUP"
if [[ -n "$_bk_dir" ]] && [[ -f "$_bk_dir/.config/kglobalshortcutsrc" ]]; then
    cp "$_bk_dir/.config/kglobalshortcutsrc" "$HOME/.config/kglobalshortcutsrc"
    ok "kglobalshortcutsrc yedekten geri yüklendi"
fi

rm -f "$HOME/.local/share/konsole/MaterialYou.colorscheme"
rm -f "$HOME/.local/share/konsole/MaterialYouAlt.colorscheme"
rm -f "$HOME/.local/share/konsole/TempMyou.profile"
rm -f "$HOME/.local/share/color-schemes/MaterialYou"*.colors
rm -f "$HOME/.local/share/color-schemes/Matugen"*.colors
ok "Caelestia'nın oluşturduğu Konsole profilleri kaldırıldı"

_DARKLY_GTK_THEME="${XDG_DATA_HOME:-$HOME/.local/share}/themes/Darkly"
_GTK4_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0"
if [[ -d "$_DARKLY_GTK_THEME" ]]; then
    info "$_DARKLY_GTK_THEME yerinde bırakılıyor (isterseniz elle silin)."
fi
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/plasma/desktoptheme/Darkly" 2>/dev/null || true
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/plasma/desktoptheme/darkly" 2>/dev/null || true
if [[ -f "$_GTK4_DIR/gtk.css.created_by_darkly_installer.bak" ]]; then
    mv -f "$_GTK4_DIR/gtk.css.created_by_darkly_installer.bak" "$_GTK4_DIR/gtk.css"
fi
if [[ -f "$_GTK4_DIR/gtk-darkly.css" || -d "$_GTK4_DIR/darkly-gtk-assets" ]]; then
    rm -f "$_GTK4_DIR/gtk-darkly.css"
    rm -rf "$_GTK4_DIR/darkly-gtk-assets"
    ok "Darkly GTK libadwaita dosyaları kaldırıldı"
fi

if [[ -n "$_bk_dir" ]]; then
    if [[ -f "$_bk_dir/.config/konsolerc" ]]; then
        cp "$_bk_dir/.config/konsolerc" "$HOME/.config/konsolerc"
        ok "konsolerc yedekten geri yüklendi"
    fi
    if [[ -d "$_bk_dir/local/konsole" ]]; then
        rm -rf "$HOME/.local/share/konsole"
        cp -r  "$_bk_dir/local/konsole" "$HOME/.local/share/konsole"
        ok "~/.local/share/konsole yedekten geri yüklendi"
    fi
fi

section "Adım 7 - Kabuk Değişikliklerini Geri Al"

restore_shell_rc() {
    local key="$1"
    local target="$2"
    local state_file="$SELECTED_BACKUP/shellrc/$key.state"
    local backup_file="$SELECTED_BACKUP/shellrc/$key"

    if [[ ! -f "$state_file" ]]; then
        return 1
    fi

    local state
    state="$(cat "$state_file" 2>/dev/null || true)"
    case "$state" in
        present)
            mkdir -p "$(dirname "$target")"
            if [[ -f "$backup_file" ]]; then
                cp "$backup_file" "$target"
                ok "$target yedekten geri yüklendi"
                return 0
            fi
            ;;
        missing)
            rm -f "$target"
            ok "$target kaldırıldı (kurulumdan önce yoktu)"
            return 0
            ;;
    esac

    return 1
}

if [[ -n "$SELECTED_BACKUP" ]]; then
    if restore_shell_rc "bashrc" "$HOME/.bashrc"; then
        SHELL_RC_RESTORED="true"
    fi
    if restore_shell_rc "zshrc" "$HOME/.zshrc"; then
        SHELL_RC_RESTORED="true"
    fi
    if restore_shell_rc "fish_config" "$HOME/.config/fish/config.fish"; then
        SHELL_RC_RESTORED="true"
    fi
fi

_RESTORE_SHELL=""
if [[ -n "$SELECTED_BACKUP" ]] && [[ -f "$SELECTED_BACKUP/previous_shell.txt" ]]; then
    _PREV_SHELL="$(cat "$SELECTED_BACKUP/previous_shell.txt")"
    if grep -x -q "$_PREV_SHELL" /etc/shells 2>/dev/null; then
        _RESTORE_SHELL="$_PREV_SHELL"
    else
        warn "Önceki kabuk ($_PREV_SHELL) /etc/shells içinde listelenmiyor. bash kullanılacak."
    fi
fi

if [[ -z "$SELECTED_BACKUP" ]] || [[ ! -f "$SELECTED_BACKUP/previous_shell.txt" ]]; then
    current_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
    if [[ -n "$current_shell" && "$current_shell" != "$(command -v bash 2>/dev/null || echo /bin/bash)" ]]; then
        info "Kabuk yedeği kaydedilmemiş, bu yüzden giriş kabuğu ($current_shell) olduğu gibi bırakıldı."
    fi
elif [[ -z "$_RESTORE_SHELL" ]]; then
    if command -v bash >/dev/null 2>&1; then
        _RESTORE_SHELL="$(command -v bash)"
    else
        _RESTORE_SHELL="/bin/bash"
    fi
fi

if [[ -n "$_RESTORE_SHELL" ]]; then
    caelestia_sudo chsh -s "$_RESTORE_SHELL" "$(id -un)" 2>/dev/null || \
        warn "Giriş kabuğu $_RESTORE_SHELL olarak değiştirilemedi. Şunu çalıştırın: chsh -s $_RESTORE_SHELL"
    ok "Giriş kabuğu $_RESTORE_SHELL olarak geri alındı"
fi

if [[ "$SHELL_RC_RESTORED" == "true" ]]; then
    info "Özgün rc dosyaları yedekten birebir geri yüklendiği için kabuk rc satırı temizliği atlandı."
else
    strip_caelestia_env() {
        local rc="$1"
        shift
        local -a patterns=()
        local prefix
        for prefix in "$@"; do
            patterns+=(-e "/^[[:space:]]*${prefix}[[:space:]]+QML2_IMPORT_PATH.*caelestia/d")
            patterns+=(-e "/^[[:space:]]*${prefix}[[:space:]]+CAELESTIA_LIB_DIR.*caelestia/d")
        done
        sed -i -E "${patterns[@]}" "$rc" 2>/dev/null || true
    }

    for rc in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.config/fish/config.fish"; do
        [[ -f "$rc" ]] || continue

        case "$rc" in
            */config.fish) strip_caelestia_env "$rc" "set -gx" "set -x" ;;
            *)             strip_caelestia_env "$rc" "export" ;;
        esac

        ok "Caelestia ortam değişkenleri $rc dosyasından kaldırıldı"
    done
fi

if [[ -f "$HOME/.config/environment.d/caelestia.conf" ]]; then
    rm -f "$HOME/.config/environment.d/caelestia.conf"
    ok "Caelestia ortam dosyası kaldırıldı"
fi

if [[ -f "$HOME/.config/plasma-workspace/env/caelestia.sh" ]]; then
    rm -f "$HOME/.config/plasma-workspace/env/caelestia.sh"
    rmdir "$HOME/.config/plasma-workspace/env" 2>/dev/null || true
    ok "Caelestia Plasma oturumu ortam betiği kaldırıldı"
fi

section "Adım 8 - Sistem Düzeyindeki Dosyaları Kaldır"

if [[ -f /etc/keyd/quickshell.conf ]]; then
    caelestia_sudo rm -f /etc/keyd/quickshell.conf
    ok "Kaldırıldı: /etc/keyd/quickshell.conf"
    caelestia_sudo rmdir /etc/keyd 2>/dev/null || true
fi

for uinput_rule in /etc/udev/rules.d/70-uinput.rules /etc/udev/rules.d/80-uinput.rules; do
    if [[ -f "$uinput_rule" ]]; then
        caelestia_sudo rm -f "$uinput_rule"
        caelestia_sudo udevadm control --reload-rules 2>/dev/null || true
        ok "udev kuralı kaldırıldı: $(basename "$uinput_rule")"
    fi
done

CCACHE_FLAG="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/ccache-enabled"
if [[ -f "$CCACHE_FLAG" ]] && [[ -f /etc/makepkg.conf ]]; then
    if caelestia_sudo sed -i 's/\(^\|[[:space:]]\)ccache\([[:space:]]\|$\)/\1!ccache\2/' /etc/makepkg.conf; then
        rm -f "$CCACHE_FLAG"
        ok "/etc/makepkg.conf içindeki ccache ayarı geri alındı"
    else
        warn "/etc/makepkg.conf içindeki ccache ayarı geri alınamadı; sahiplik işareti korunuyor."
    fi
fi

if [[ -f /etc/sudoers.d/ydotoold-nopasswd ]]; then
    caelestia_sudo rm -f /etc/sudoers.d/ydotoold-nopasswd
    ok "sudoers kuralı kaldırıldı: ydotoold-nopasswd"
fi

if [[ -f /etc/sudoers.d/caelestia-sddm-sync ]]; then
    caelestia_sudo rm -f /etc/sudoers.d/caelestia-sddm-sync
    ok "sudoers kuralı kaldırıldı: caelestia-sddm-sync"
fi

if [[ -d /usr/share/sddm/themes/caelestia ]]; then
    caelestia_sudo rm -rf /usr/share/sddm/themes/caelestia
    ok "SDDM teması kaldırıldı: /usr/share/sddm/themes/caelestia"
fi
for dropin in /etc/sddm.conf.d/caelestia.conf /etc/sddm.conf.d/zz-caelestia.conf; do
    if [[ -f "$dropin" ]]; then
        caelestia_sudo rm -f "$dropin"
        ok "SDDM ek yapılandırma dosyası kaldırıldı: $(basename "$dropin")"
    fi
done
SDDM_CONF_BACKUP="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/sddm.conf.theme-current"
if command -v kwriteconfig6 >/dev/null 2>&1; then
    if [[ -f "$SDDM_CONF_BACKUP" ]]; then
        PREVIOUS_CURRENT="$(cat "$SDDM_CONF_BACKUP")"
        if [[ "$PREVIOUS_CURRENT" == "#none" ]]; then
            caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current --delete 2>/dev/null || true
            ok "Giriş ekranı tema seçimi /etc/sddm.conf dosyasından kaldırıldı"
        else
            caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current "$PREVIOUS_CURRENT" 2>/dev/null || true
            ok "/etc/sddm.conf içindeki giriş ekranı teması geri yüklendi (${PREVIOUS_CURRENT})"
        fi
        rm -f "$SDDM_CONF_BACKUP"
    elif [[ "$(kreadconfig6 --file /etc/sddm.conf --group Theme --key Current 2>/dev/null || true)" == "caelestia" ]]; then
        caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current --delete 2>/dev/null || true
        ok "Giriş ekranı tema seçimi /etc/sddm.conf dosyasından kaldırıldı"
    fi
fi

if [[ -f /usr/local/bin/caelestia-greeter-sync ]]; then
    caelestia_sudo rm -f /usr/local/bin/caelestia-greeter-sync
    ok "Giriş ekranı eşitleme yardımcısı kaldırıldı: caelestia-greeter-sync"
fi
if [[ -f /etc/plasmalogin.conf ]] && command -v kwriteconfig6 >/dev/null 2>&1; then
    caelestia_sudo kwriteconfig6 --file /etc/plasmalogin.conf --group Greeter --group Wallpaper --group org.kde.image --group General --key Image --delete 2>/dev/null || true
    ok "Giriş ekranı duvar kâğıdı /etc/plasmalogin.conf dosyasından kaldırıldı"
fi
PLASMALOGIN_HOME="$(getent passwd plasmalogin | cut -d: -f6)"
if [[ -n "$PLASMALOGIN_HOME" && "$PLASMALOGIN_HOME" != "/" ]]; then
    if [[ -d "$PLASMALOGIN_HOME/wallpapers/caelestia" ]]; then
        caelestia_sudo rm -rf "$PLASMALOGIN_HOME/wallpapers/caelestia"
        ok "Giriş ekranındaki duvar kâğıdı kopyası kaldırıldı"
    fi
    for file in kdeglobals plasmarc kxkbrc kcminputrc plasma-localerc; do
        [[ -f "$PLASMALOGIN_HOME/.config/$file" ]] && caelestia_sudo rm -f "$PLASMALOGIN_HOME/.config/$file"
    done
    if [[ -d "$PLASMALOGIN_HOME/.local/share/color-schemes" ]]; then
        caelestia_sudo rm -f "$PLASMALOGIN_HOME/.local/share/color-schemes/Matugen"*.colors
        ok "Giriş ekranındaki renk şeması kopyaları kaldırıldı"
    fi
fi

CLI_JSON="$HOME/.config/caelestia/cli.json"
if [[ -f "$CLI_JSON" ]] && command -v python3 &>/dev/null; then
    python3 - "$CLI_JSON" <<'PYEOF'
import json, sys, os, re
cli_path = sys.argv[1]
if not os.path.exists(cli_path):
    sys.exit(0)
with open(cli_path) as f:
    config = json.load(f)
changed = False
ours = re.compile(
    r'\s*&&\s*sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook'
    r'|sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook\s*&&\s*'
    r'|sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook'
)
for section in ("wallpaper", "theme"):
    hook = config.get(section, {}).get("postHook", "")
    if not hook:
        continue
    cleaned = ours.sub('', hook).strip()
    if cleaned != hook:
        changed = True
        if cleaned:
            config[section]["postHook"] = cleaned
        else:
            del config[section]["postHook"]
if changed:
    with open(cli_path, "w") as f:
        json.dump(config, f, indent=4)
PYEOF
    ok "SDDM sonrası kancaları (postHook) cli.json dosyasından kaldırıldı"
fi

rm -f "$HOME/.config/caelestia/templates/sddm-theme.conf"

for link in /usr/local/bin/sass /usr/local/bin/qdbus6 /usr/local/bin/caelestia /usr/local/bin/wl-clip-persist /usr/local/bin/gpu-screen-recorder; do
    if [[ -L "$link" ]]; then
        caelestia_sudo rm -f "$link"
        ok "Kaldırıldı: $link"
    fi
done

for effect_lib in /usr/lib/qt6/plugins/kwin/effects/plugins/kwin_workspace_tracker.so /usr/lib64/qt6/plugins/kwin/effects/plugins/kwin_workspace_tracker.so; do
    if [[ -f "$effect_lib" ]]; then
        caelestia_sudo rm -f "$effect_lib"
        ok "Sistem KWin efekti kaldırıldı: $effect_lib"
    fi
done

if groups "$(id -un)" | grep -q '\binput\b'; then
    caelestia_sudo gpasswd -d "$(id -un)" input 2>/dev/null || \
        warn "Kullanıcı input grubundan çıkarılamadı. Şunu çalıştırın: sudo gpasswd -d $(id -un) input"
    ok "$(id -un) kullanıcısı 'input' grubundan çıkarıldı (bir sonraki girişte etkinleşir)"
fi

if [[ "$REMOVE_PACKAGES" == "true" ]]; then
    section "Adım 9 - Paketleri Kaldır (İsteğe Bağlı)"

    ARCH_PACKAGES=(
        quickshell matugen
        foot eza fastfetch starship btop
        fuzzel swappy satty gpu-screen-recorder slurp grim
        wl-clipboard cliphist wl-clip-persist app2unit libcava
        brightnessctl ddcutil tesseract tesseract-data-eng
        bat ripgrep lazygit jq trash-cli inotify-tools
        imagemagick sassc xdg-utils xdg-user-dirs spectacle
        adw-gtk-theme papirus-icon-theme darkly darkly-bin
        ttf-jetbrains-mono-nerd ttf-material-symbols-variable
        ttf-rubik-vf ttf-cascadia-code-nerd
    )

    FEDORA_PACKAGES=(
        quickshell-git matugen
        foot eza fastfetch starship btop
        fuzzel swappy satty gpu-screen-recorder gpu-screen-recorder-ui slurp grim
        wl-clipboard cliphist wl-clip-persist app2unit libcava libcava-devel
        brightnessctl ddcutil tesseract tesseract-langpack-eng
        bat ripgrep jq trash-cli inotify-tools
        ImageMagick sassc xdg-utils xdg-user-dirs spectacle
        adw-gtk3-theme papirus-icon-theme darkly
        google-rubik-fonts
    )

    DEBIAN_PACKAGES=(
        quickshell matugen
        foot eza fastfetch starship btop
        fuzzel swappy satty gpu-screen-recorder slurp grim
        wl-clipboard cliphist wl-clip-persist app2unit cava libcava
        brightnessctl ddcutil tesseract-ocr tesseract-ocr-eng
        jq yq trash-cli inotify-tools
        imagemagick sassc xdg-utils kde-spectacle
        adw-gtk3 adw-gtk3-theme papirus-icon-theme darkly
    )

    case "$BASE_DISTRO" in
        arch)
            _pkg_list=("${ARCH_PACKAGES[@]}")
            _remove_cmd=(yay -Rns --noconfirm)
            ;;
        fedora)
            _pkg_list=("${FEDORA_PACKAGES[@]}")
            _remove_cmd=(caelestia_sudo dnf remove -y)
            ;;
        debian)
            _pkg_list=("${DEBIAN_PACKAGES[@]}")
            _remove_cmd=(caelestia_sudo apt-get remove -y)
            ;;
        *)
            _pkg_list=()
            _remove_cmd=()
            ;;
    esac

    if [[ ${#_pkg_list[@]} -gt 0 ]]; then
        mapfile -t _installed < <(filter_installed "${_pkg_list[@]}")
        if [[ ${#_installed[@]} -eq 0 ]]; then
            skip "Listelenen paketlerin hiçbiri kurulu değil"
        else
            warn "Caelestia'nın kurduğu, aynı zamanda yaygın masaüstü araçları olan paketler:"
            for _i in "${!_installed[@]}"; do
                printf '  %2d) %s\n' "$((_i + 1))" "${_installed[_i]}"
            done
            echo "  Kaldırılacakların numaralarını girin (ör. 1 3 5-9), tümü için 'hepsi' yazın"
            echo "  ya da hepsini tutmak için Enter tuşuna basın."

            _selected=()
            read -r -p "Seçim [hepsini tut]: " _pkg_choice || _pkg_choice=""
            case "${_pkg_choice,,}" in
                all|a|hepsi|tümü|tumu)
                    _selected=("${_installed[@]}")
                ;;
                *)
                    mapfile -t _idx < <(select_indices "${#_installed[@]}" "$_pkg_choice")
                    for _n in "${_idx[@]}"; do
                        _selected+=("${_installed[_n]}")
                    done
                ;;
            esac

            if [[ ${#_selected[@]} -gt 0 ]]; then
                "${_remove_cmd[@]}" "${_selected[@]}" 2>/dev/null || \
                    warn "Bazı paketler otomatik olarak kaldırılamadı. Elle denetleyin."
                ok "${#_selected[@]} paket kaldırıldı"
            else
                skip "Paket kaldırma atlandı"
            fi
        fi
    fi

    if command -v caelestia >/dev/null 2>&1 || python3 -m caelestia --help &>/dev/null 2>&1; then
        caelestia_sudo pip3 uninstall -y caelestia 2>/dev/null || true
        pip3 uninstall -y caelestia 2>/dev/null || true
        ok "caelestia pip paketi kaldırıldı"
    fi

    if command -v uv >/dev/null 2>&1; then
        uv tool uninstall kde-material-you-colors 2>/dev/null || true
        ok "uv araçları kaldırıldı: kde-material-you-colors"
    fi

    if command -v kpackagetool6 >/dev/null 2>&1; then
        if kpackagetool6 -t KWin/Script -s krohnkite >/dev/null 2>&1; then
            kpackagetool6 -t KWin/Script -r krohnkite 2>/dev/null || true
            ok "Krohnkite KWin betiği kaldırıldı"
        fi
        # Only the per-user copy is Caelestia's: it builds one where no plasmyr-git package
        # exists. The package belongs to pacman and is left to the user.
        if [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/kwin/scripts/plasmyr" ]]; then
            kpackagetool6 -t KWin/Script -r plasmyr 2>/dev/null || true
            kwriteconfig6 --file kwinrc --group "Plugins" --key "plasmyrEnabled" "false" 2>/dev/null || true
            ok "Plasmyr KWin betiği kaldırıldı"
        fi
    fi
    if command -v pacman >/dev/null 2>&1 && pacman -Q plasmyr-git >/dev/null 2>&1; then
        info "Plasmyr (plasmyr-git) kurulu bırakıldı; kaldırmak için: sudo pacman -R plasmyr-git"
    fi
else
    skip "Paket kaldırma atlandı (kullanıcı paketleri tutmayı seçti)"
fi

section "Adım 10 - Önbelleği ve Derleme Çıktılarını Temizle"

for build_dir in "$BUNDLE_DIR/shell/build" "$BUNDLE_DIR/shell/plugin/build"; do
    if [[ -d "$build_dir" ]]; then
        rm -rf "$build_dir"
        ok "Derleme dizini kaldırıldı: $build_dir"
    fi
done

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde"
if [[ -d "$CACHE_DIR" ]]; then
    read -r -p "$CACHE_DIR konumundaki kurulum önbelleği kaldırılsın mı? [e/H]: " _cache_confirm
    if answer_is_yes "$_cache_confirm"; then
        rm -rf "$CACHE_DIR"
        ok "Kurulum önbelleği kaldırıldı"
    else
        skip "Kurulum önbelleği tutuldu: $CACHE_DIR"
    fi
fi

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia"
if [[ -d "$STATE_DIR" ]]; then
    rm -rf "$STATE_DIR"
    ok "Kaldırıldı: $STATE_DIR"
fi

section "Adım 11 - KDE'yi Yeniden Yükle"

qdbus6 org.kde.KWin /KWin reconfigure                    2>/dev/null || true
systemctl --user restart plasma-kglobalaccel.service      2>/dev/null || true
kbuildsycoca6 --noincremental                             2>/dev/null || true

if command -v lookandfeeltool >/dev/null 2>&1; then
    if [[ -n "$PREVIOUS_LOOKANDFEEL" ]]; then
        info "Önceki KDE görünüm ve davranışı yeniden uygulanıyor: $PREVIOUS_LOOKANDFEEL"
        lookandfeeltool --apply "$PREVIOUS_LOOKANDFEEL" 2>/dev/null || \
            warn "$PREVIOUS_LOOKANDFEEL lookandfeeltool ile uygulanamadı."
    elif [[ "$THEME_RESTORED_FROM_BACKUP" == "true" ]]; then
        info "Tema yedekten geri yüklendiği için Breeze görünüm ve davranışı uygulanmıyor."
    else
        lookandfeeltool --apply "org.kde.breeze.desktop" 2>/dev/null || true
    fi
fi

# A look-and-feel apply can take plasmashell down with it. Ending on a session with
# no panels is exactly what this uninstall is being fixed for, so check it once more.
if command -v plasmashell >/dev/null 2>&1; then
    if ! systemctl --user is-active --quiet plasma-plasmashell.service 2>/dev/null &&
       ! pgrep -x plasmashell >/dev/null 2>&1; then
        systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 ||
            { plasmashell >/dev/null 2>&1 & }
        ok "plasmashell yeniden başlatıldı"
    fi
fi

ok "KDE yeniden yüklendi"

section "Kaldırma Tamamlandı"
echo
ok "Caelestia kaldırıldı."
echo
echo "  Özgün yapılandırmalarınızın yedekleri şurada:  $BUNDLE_DIR/backups/"
echo
warn "Tüm değişikliklerin tam olarak uygulanması için oturumu kapatıp yeniden açın."
echo

read -r -p "Oturum şimdi kapatılsın mı? (e/H): " response
case "$response" in
    [yY][eE][sS]|[yY]|[eE]|[eE][vV][eE][tT])
        echo "Oturum kapatılıyor..."
        qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout 2>/dev/null
        ;;
    *)
        echo "Betikten çıkılıyor. Daha sonra oturumu elle kapatmayı unutmayın."
        ;;
esac
