#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/install-kind.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/install-fs.sh"
# shellcheck source=scripts/lib/packages.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/sddm-lock.sh"

BUNDLE_DIR="${BUNDLE_DIR:?BUNDLE_DIR ayarlı değil}"
SRC_DIR="$BUNDLE_DIR/src/sddm"

if [[ "${INSTALL_SDDM:-true}" != "true" ]]; then
    skip "SDDM teması seçilmedi."
    exit 0
fi

echo
echo ""
info "Caelestia giriş ekranı yapılandırılıyor"
echo ""

THEME_NAME="caelestia"
INSTALL_DIR="/usr/share/sddm/themes/$THEME_NAME"
SYNC_SCRIPT="$INSTALL_DIR/scripts/sync.sh"

installed_variant() {
    [[ -f "$1/metadata.desktop" ]] || return 1

    if [[ -d "$1/lockscreen" ]]; then
        printf 'lock\n'
    elif [[ -d "$1/singletons" ]]; then
        printf 'mini\n'
    else
        printf 'full\n'
    fi
}

VARIANT="${SDDM_THEME_VARIANT:-}"
if [[ -z "$VARIANT" ]]; then
    VARIANT="$(installed_variant "$INSTALL_DIR")" || VARIANT="lock"
fi
case "$VARIANT" in
    full|mini|lock) ;;
    *) die "Bilinmeyen SDDM tema çeşidi: $VARIANT" ;;
esac

THEME_SOURCE="$SRC_DIR/themes/$VARIANT"
FONT_SOURCE="$BUNDLE_DIR/src/kde/shells/caelestia.desktop/contents/fonts/GoogleSansFlex.ttf"

if install_is_packaged; then
    THEME_SOURCE="$INSTALL_DIR"
    FONT_SOURCE="$INSTALL_DIR/assets/google-sans-flex/GoogleSansFlex.ttf"
    if [[ ! -f "$INSTALL_DIR/theme.conf" ]]; then
        die "Paketin giriş ekranı teması $INSTALL_DIR konumunda kurulu değil"
    fi
else
    if [[ ! -d "$THEME_SOURCE" ]]; then
        die "SDDM tema kaynağı bulunamadı: $THEME_SOURCE"
    fi
    if [[ "$VARIANT" == "lock" ]]; then
        LOCK_STAGE="$(mktemp -d)"
        trap 'rm -rf "$LOCK_STAGE"' EXIT
        assemble_lock_theme "$BUNDLE_DIR" "$LOCK_STAGE"
        THEME_SOURCE="$LOCK_STAGE"
    fi
fi

ALL_OK=true

register_greeter_sync() {
    local label="${1:-Giriş ekranı yapılandırıldı.}"

    POSTHOOK_CMD="sudo -n $SYNC_SCRIPT --posthook"
    CLI_JSON="$HOME/.config/caelestia/cli.json"

    if command -v python3 &>/dev/null; then
        python3 - "$CLI_JSON" "$POSTHOOK_CMD" <<'PYEOF'
import json, os, re, sys

cli_path, hook_cmd = sys.argv[1], sys.argv[2]

config = {}
if os.path.exists(cli_path):
    with open(cli_path) as f:
        config = json.load(f)

# Assign rather than append: any posthook of ours comes out first, then the
# current one goes in once, so re-running does not stack copies and a path left by
# the other display manager's install does not survive. A hook the user wrote is
# kept in front of ours; every other key is untouched.
#
# Only the two helpers this installer owns are recognised, the pair
# uninstall.sh recognises too: matching any `--posthook` command would delete a
# posthook the user wrote for a tool of their own.
HELPERS = r"sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook"
ours = re.compile(
    r"\s*&&\s*" + HELPERS
    + r"|" + HELPERS + r"\s*&&\s*"
    + r"|" + HELPERS
)

for section in ("wallpaper", "theme"):
    config.setdefault(section, {})
    existing = config[section].get("postHook", "")
    if isinstance(existing, str):
        cleaned = ours.sub("", existing).strip()
        config[section]["postHook"] = f"{cleaned} && {hook_cmd}" if cleaned else hook_cmd

os.makedirs(os.path.dirname(cli_path), exist_ok=True)
with open(cli_path, "w") as f:
    json.dump(config, f, indent=4)
    f.write("\n")
PYEOF
        ok "Sonraki kanca (posthook) cli.json içine kaydedildi"
    else
        warn "python3 bulunamadı, posthook kaydı atlanıyor. Duvar kâğıdı ve renk değişiklikleri giriş ekranına otomatik eşitlenmeyecek."
        ALL_OK=false
    fi

    # The rule is checked before it is installed: a malformed file in sudoers.d stops
    # sudo working for the whole machine, and $USER is only an environment variable, so
    # the name comes from id instead.
    local target_user="${SUDO_USER:-$(id -un)}"
    if [[ ! "$target_user" =~ ^[A-Za-z0-9._-]+$ ]]; then
        warn "Giriş ekranı eşitlemesinin hangi kullanıcıya ait olduğu anlaşılamadı (alınan: '$target_user')."
        ALL_OK=false
        return
    fi

    local rule_tmp
    rule_tmp="$(mktemp)"
    printf '%s ALL=(root) NOPASSWD: %s\n' "$target_user" "$SYNC_SCRIPT" > "$rule_tmp"

    if ! caelestia_sudo visudo -cf "$rule_tmp"; then
        rm -f "$rule_tmp"
        warn "$SYNC_SCRIPT için oluşturulan sudoers kuralı doğrulanamadı; sudoers olduğu gibi bırakılıyor."
        ALL_OK=false
        return
    fi

    SUDOERS_FILE="/etc/sudoers.d/caelestia-sddm-sync"
    if caelestia_sudo install -m 0440 -o root -g root "$rule_tmp" "$SUDOERS_FILE"; then
        rm -f "$rule_tmp"
        ok "$SYNC_SCRIPT için sudoers ek dosyası yazıldı."
    else
        rm -f "$rule_tmp"
        warn "$SUDOERS_FILE yazılamadı; giriş ekranı temayı izlemeyecek."
        ALL_OK=false
    fi

    if [[ "$ALL_OK" == "true" ]]; then
        ok "$label"
    else
        warn "Giriş ekranı uyarılarla kuruldu. Yukarıdaki çıktıyı gözden geçirin."
    fi
}

is_plasmalogin_active() {
    local target
    target="$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)"

    case "$target" in
        *plasmalogin*) return 0 ;;
        *sddm*) return 1 ;;
    esac

    if systemctl is-active plasmalogin.service &>/dev/null || \
       systemctl is-enabled plasmalogin.service &>/dev/null; then
        return 0
    fi
    if systemctl is-active sddm.service &>/dev/null || \
       systemctl is-enabled sddm.service &>/dev/null; then
        return 1
    fi
    if [[ -e /etc/plasmalogin.conf ]] && ! command -v sddm >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

DISPLAY_MANAGER="sddm"
if is_plasmalogin_active; then
    DISPLAY_MANAGER="plasmalogin"
fi

if [[ "$DISPLAY_MANAGER" == "plasmalogin" ]]; then
    if install_is_packaged; then
        SYNC_SCRIPT="$INSTALL_DIR/scripts/sync.sh"
        if [[ ! -x "$SYNC_SCRIPT" ]]; then
            die "Paketin giriş ekranı yardımcısı $SYNC_SCRIPT konumunda kurulu değil"
        fi
    else
        SYNC_SCRIPT="/usr/local/bin/caelestia-greeter-sync"

        caelestia_sudo install -d -m 0755 /usr/local/bin
        # The helper is granted NOPASSWD sudo and run as root, so it is copied with the
        # link refused rather than followed: `install` here would have taken whatever a
        # planted symlink pointed at.
        if ! privileged_copy_file "$SRC_DIR/sync.sh" "$SYNC_SCRIPT" 0755; then
            die "Giriş ekranı yardımcısı $SRC_DIR/sync.sh konumundan kurulamadı"
        fi
        ok "Giriş ekranı eşitleme yardımcısı kuruldu: $SYNC_SCRIPT"
    fi

    if sync_output="$(caelestia_sudo "$SYNC_SCRIPT" 2>&1)"; then
        ok "İlk giriş ekranı eşitlemesi tamamlandı."
    else
        warn "İlk giriş ekranı eşitlemesi uyarılar verdi (ölümcül değil):"
        if [[ -n "$sync_output" ]]; then
            printf '%s\n' "$sync_output" | sed -e 's/\[WARN\]/uyarı:/g' -e 's/\[ERR\]/hata:/g' -e 's/^/  /'
        fi
        ALL_OK=false
    fi

    register_greeter_sync "Giriş ekranı Plasma Login için yapılandırıldı."
    exit 0
fi

if install_is_packaged; then
    skip "Görüntü yöneticisinin bağımlılıkları pakete ait."
elif [[ "${BASE_DISTRO:-}" == "arch" ]]; then
    SDDM_DEPS=(sddm qt6-declarative qt6-5compat qt6-svg qt6-multimedia)
    MISSING=()
    for pkg in "${SDDM_DEPS[@]}"; do
        if ! pacman -Qq "$pkg" &>/dev/null; then
            MISSING+=("$pkg")
        fi
    done
    if [[ ${#MISSING[@]} -gt 0 ]]; then
        info "SDDM bağımlılıkları kuruluyor: ${MISSING[*]}"
        caelestia_sudo pacman -S --noconfirm "${MISSING[@]}"
    fi
    ok "Bağımlılıklar karşılandı."
elif [[ "${BASE_DISTRO:-}" == "fedora" ]]; then
    SDDM_DEPS=(sddm qt6-qtdeclarative qt6-qt5compat qt6-qtsvg qt6-qtmultimedia)
    MISSING=()
    for pkg in "${SDDM_DEPS[@]}"; do
        if ! rpm -q "$pkg" &>/dev/null; then
            MISSING+=("$pkg")
        fi
    done
    if [[ ${#MISSING[@]} -gt 0 ]]; then
        info "SDDM bağımlılıkları kuruluyor: ${MISSING[*]}"
        caelestia_sudo dnf install -y "${MISSING[@]}"
    fi
    ok "Bağımlılıklar karşılandı."
elif [[ "${BASE_DISTRO:-}" == "debian" ]]; then
    SDDM_DEPS=(sddm qml6-module-qtquick qt6-5compat-dev libqt6svg6 qt6-multimedia-dev)
    MISSING=()
    for pkg in "${SDDM_DEPS[@]}"; do
        if ! dpkg -s "$pkg" &>/dev/null 2>&1; then
            MISSING+=("$pkg")
        fi
    done
    if [[ ${#MISSING[@]} -gt 0 ]]; then
        info "SDDM bağımlılıkları kuruluyor: ${MISSING[*]}"
        caelestia_sudo apt-get install -y "${MISSING[@]}"
    fi
    ok "Bağımlılıklar karşılandı."
else
    warn "Desteklenmeyen dağıtım ($BASE_DISTRO). SDDM Qt6 bağımlılıkları elle kurulmalı."
    ALL_OK=false
fi

install_theme_files() {
    # Everything below is copied as root out of a tree this user can write. A link in
    # that tree is either followed - disclosing what it points at into a world-readable
    # theme directory - or left for root to open later, so the tree has to be plain.
    if ! tree_has_no_symlinks "$THEME_SOURCE"; then
        die "$THEME_SOURCE konumundaki giriş ekranı tema kaynağı sembolik bağ içeriyor; root olarak kurulması reddediliyor."
    fi

    if [[ -d "$INSTALL_DIR" ]]; then
        caelestia_sudo rm -rf "$INSTALL_DIR"
    fi

    caelestia_sudo mkdir -p "$INSTALL_DIR"
    # Copied file by file as root with O_NOFOLLOW rather than with `cp -r`: the tree was
    # checked a moment ago, and a link planted since then is refused by the kernel instead
    # of being followed or left for root to open later.
    if ! privileged_copy_tree "$THEME_SOURCE" "$INSTALL_DIR"; then
        die "Giriş ekranı teması $THEME_SOURCE konumundan kurulamadı."
    fi
    caelestia_sudo mkdir -p "$INSTALL_DIR/scripts"
    if ! privileged_copy_file "$SRC_DIR/sync.sh" "$INSTALL_DIR/scripts/sync.sh" 0644; then
        die "Giriş ekranı yardımcısı $SRC_DIR/sync.sh konumundan kurulamadı"
    fi

    caelestia_sudo mkdir -p "$INSTALL_DIR/assets/google-sans-flex"
    if [[ -f "$FONT_SOURCE" ]]; then
        if ! privileged_copy_file "$FONT_SOURCE" "$INSTALL_DIR/assets/google-sans-flex/GoogleSansFlex.ttf" 0644; then
            warn "GoogleSansFlex.ttf $FONT_SOURCE konumundan kurulamadı; tema yazıları düzgün görünmeyebilir."
            ALL_OK=false
        fi
    else
        warn "GoogleSansFlex.ttf $FONT_SOURCE konumunda bulunamadı; tema yazıları düzgün görünmeyebilir."
        ALL_OK=false
    fi

    if [[ "$VARIANT" == "mini" ]]; then
        if [[ -d "$SRC_DIR/themes/full/components/shapes" ]]; then
            if ! tree_has_no_symlinks "$SRC_DIR/themes/full/components/shapes"; then
                die "$SRC_DIR/themes/full/components/shapes içindeki şekil bileşenleri sembolik bağ içeriyor; root olarak kurulmaları reddediliyor."
            fi
            caelestia_sudo mkdir -p "$INSTALL_DIR/components/shapes"
            if ! privileged_copy_tree "$SRC_DIR/themes/full/components/shapes" "$INSTALL_DIR/components/shapes"; then
                die "Şekil bileşenleri $SRC_DIR/themes/full/components/shapes konumundan kurulamadı."
            fi
        else
            warn "Şekil bileşenleri $SRC_DIR/themes/full/components/shapes konumunda bulunamadı; mini tema düzgün görünmeyecek."
            ALL_OK=false
        fi
    fi

    caelestia_sudo find "$INSTALL_DIR" -type d -exec chmod 755 {} +
    caelestia_sudo find "$INSTALL_DIR" -type f -exec chmod 644 {} +
    caelestia_sudo chmod 755 "$SYNC_SCRIPT"
    ok "Tema dosyaları kuruldu: $INSTALL_DIR ($VARIANT çeşidi)"
}

if install_is_packaged; then
    skip "Tema dosyaları pakete ait."
else
    install_theme_files
fi

for required in theme.conf metadata.desktop Main.qml; do
    if [[ ! -e "/usr/share/sddm/themes/$THEME_NAME/$required" ]]; then
        warn "$INSTALL_DIR/$required eksik: SDDM bu temayı yok sayıp varsayılanı gösterecek."
        ALL_OK=false
    fi
done

theme_qt_version() {
    sed -n 's/^[[:space:]]*QtVersion[[:space:]]*=[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' "$1" 2>/dev/null | tail -n 1
}

greeter_binary_for_qt() {
    if [[ "$1" == "5" ]]; then
        printf '%s\n' sddm-greeter
    else
        printf 'sddm-greeter-qt%s\n' "$1"
    fi
}

greeter_path_for_qt() {
    local name path
    name="$(greeter_binary_for_qt "$1")"

    if path="$(command -v "$name" 2>/dev/null)" && [[ -n "$path" ]]; then
        printf '%s\n' "$path"
        return 0
    fi

    local dir
    for dir in /usr/bin /usr/local/bin /usr/lib/sddm /usr/libexec/sddm; do
        if [[ -x "$dir/$name" ]]; then
            printf '%s\n' "$dir/$name"
            return 0
        fi
    done

    return 1
}

verify_theme_greeter() {
    local metadata="$INSTALL_DIR/metadata.desktop"
    local version path
    version="$(theme_qt_version "$metadata")"
    if [[ -z "$version" ]]; then
        warn "$metadata bir QtVersion bildirmiyor; bu yüzden SDDM bu Qt 6 temasını Qt 5 karşılayıcısıyla çalıştırırdı."
        return 1
    fi

    path="$(greeter_path_for_qt "$version")" || path=""
    if [[ -z "$path" ]]; then
        warn "SDDM’de temayı çalıştıracak $(greeter_binary_for_qt "$version") yok."
        return 1
    fi

    ok "Tema $(basename -- "$path") ile çalışıyor (Qt $version)."
}

THEME_RUNNABLE=true
if ! verify_theme_greeter; then
    THEME_RUNNABLE=false
    ALL_OK=false
fi

remove_theme_selection() {
    local dropin
    for dropin in /etc/sddm.conf.d/zz-caelestia.conf /etc/sddm.conf.d/caelestia.conf; do
        if [[ -f "$dropin" ]]; then
            caelestia_sudo rm -f "$dropin"
            ok "SDDM tema ek dosyası kaldırıldı: $(basename -- "$dropin")"
        fi
    done

    command -v kwriteconfig6 >/dev/null 2>&1 || return 0

    local backup="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/sddm.conf.theme-current"
    local current=""
    if [[ -f "$backup" ]]; then
        current="$(cat "$backup")"
    else
        current="$(kreadconfig6 --file /etc/sddm.conf --group Theme --key Current 2>/dev/null || true)"
        [[ "$current" == "$THEME_NAME" ]] || return 0
    fi

    if [[ "$current" == "#none" ]]; then
        caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current --delete 2>/dev/null || true
    else
        caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current "$current" 2>/dev/null || true
    fi
    rm -f "$backup"
    ok "Giriş ekranı tema seçimi geri yüklendi."
}

mkdir -p "$HOME/.config/caelestia/templates"
if [[ -f "$THEME_SOURCE/theme.conf.template" ]]; then
    cp "$THEME_SOURCE/theme.conf.template" "$HOME/.config/caelestia/templates/sddm-theme.conf"
    ok "Şablon yapılandırması oluşturuldu."
fi

if install_is_packaged; then
    skip "Tema seçimi pakete ait."
    if [[ "$THEME_RUNNABLE" != "true" ]]; then
        warn "Paket temayı yine de seçiyor. Yukarıdaki karşılayıcı kurulana kadar [Theme] Current değerini başka bir temaya yöneltin."
    fi
elif [[ "$THEME_RUNNABLE" != "true" ]]; then
    warn "Tema kuruldu ama seçilmeden bırakıldı: başlayamayan bir giriş ekranı varsayılandan kötüdür."
    warn "Yukarıdaki karşılayıcıyı kurun, sonra 'caelestia login-screen' komutunu çalıştırın."
    remove_theme_selection
else
caelestia_sudo mkdir -p /etc/sddm.conf.d
if [[ "$VARIANT" == "lock" ]]; then
    lock_theme_dropin | caelestia_sudo tee /etc/sddm.conf.d/zz-caelestia.conf >/dev/null
else
cat <<'DROPIN' | caelestia_sudo tee /etc/sddm.conf.d/zz-caelestia.conf >/dev/null
[General]
GreeterEnvironment=QML_XHR_ALLOW_FILE_READ=1

[Theme]
Current=caelestia
DROPIN
fi
caelestia_sudo rm -f /etc/sddm.conf.d/caelestia.conf
ok "SDDM yapılandırma ek dosyası oluşturuldu."

SDDM_CONF_BACKUP="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/sddm.conf.theme-current"
if command -v kwriteconfig6 >/dev/null 2>&1; then
    if [[ ! -f "$SDDM_CONF_BACKUP" ]] && command -v kreadconfig6 >/dev/null 2>&1; then
        mkdir -p "$(dirname -- "$SDDM_CONF_BACKUP")"
        PREVIOUS_CURRENT="$(kreadconfig6 --file /etc/sddm.conf --group Theme --key Current 2>/dev/null || true)"
        printf '%s\n' "${PREVIOUS_CURRENT:-#none}" > "$SDDM_CONF_BACKUP"
    fi
    caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current "$THEME_NAME" 2>/dev/null \
        && ok "Tema /etc/sddm.conf içinde de seçildi." \
        || warn "/etc/sddm.conf yazılamadı; tek seçim ek dosyada."
fi
fi

for conf in /usr/lib/sddm/sddm.conf.d/*.conf /etc/sddm.conf /etc/sddm.conf.d/*.conf; do
    [[ -f "$conf" ]] || continue
    CURRENT_LINE="$(grep -E '^[[:space:]]*Current[[:space:]]*=' "$conf" 2>/dev/null | tail -n 1 || true)"
    [[ -n "$CURRENT_LINE" ]] || continue
    info "${conf}: ${CURRENT_LINE// /}"
done

register_greeter_sync "SDDM teması kuruldu."
