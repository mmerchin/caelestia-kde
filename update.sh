#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$PATH"

set -uo pipefail
# Character ranges like [a-z] skip letters such as "i" under tr_TR collation; keep them ASCII.
export LC_COLLATE=C

source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib/privileges.sh"
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib/install-fs.sh"
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib/runtime-dir.sh"
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib/submodules.sh"

section() {
    local title="$1"
    echo
    echo "-------------------------------------------------------------"
    echo "  $title"
    echo "-------------------------------------------------------------"
}

export BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$BUNDLE_DIR" || die "$BUNDLE_DIR dizinine girilemedi"

# Prevent concurrent update runs from racing on git/CMake/config writes.
caelestia_runtime_dir || die "Güncelleme kilidi için çalışma zamanı dizini güvenceye alınamadı."
exec 9>"$CAELESTIA_RUNTIME_DIR/update.lock"
flock -n 9 || { echo "Başka bir Caelestia güncellemesi zaten çalışıyor."; exit 1; }

section "Adım 1 - Kaynak Kodu Güncellemesi"

info "Bağımlılıklar denetleniyor..."
for cmd in git cmake make; do
    if ! command -v "$cmd" &> /dev/null; then
        die "Gerekli '$cmd' komutu eksik. Lütfen önce onu kurun."
    fi
done

if [ -d "$BUNDLE_DIR/.git" ]; then
    info "Uzak dallar alınıyor..."
    git -C "$BUNDLE_DIR" fetch origin || warn "origin deposundan veri alınamadı. Ağ sorunu olabilir mi?"

    STASHED=0
    if ! git -C "$BUNDLE_DIR" diff-index --quiet HEAD --; then
        warn "Depoda işlenmemiş değişiklikleriniz var."
        info "Yerel değişiklikleriniz git stash ile saklanıyor..."
        git -C "$BUNDLE_DIR" stash -m "Caelestia güncellemesi öncesi otomatik saklama" || die "Değişiklikler git stash ile saklanamadı."
        STASHED=1
    fi

    if [ -n "${1:-}" ]; then
        BRANCH="$1"
        if [[ "$BRANCH" != "main" && "$BRANCH" != "dev" ]]; then
            warn "'$BRANCH' dalına izin verilmiyor. main dalına dönülüyor."
            BRANCH="main"
        fi
        info "Verilen dal kullanılıyor: $BRANCH"
    else
        if [ -t 1 ]; then
            BRANCHES="main dev"
            echo
            info "Kullanılabilir uzak dallar (varsayılan: main):"
            select BRANCH in $BRANCHES; do
                if [ -z "$REPLY" ]; then
                    BRANCH="main"
                    info "Varsayılan dal seçildi: $BRANCH"
                    break
                elif [ -n "$BRANCH" ]; then
                    info "Seçilen dal: $BRANCH"
                    break
                else
                    warn "Geçersiz seçim. Geçerli bir numara girin ya da main için Enter tuşuna basın."
                fi
            done
        else
            BRANCH=$(git -C "$BUNDLE_DIR" rev-parse --abbrev-ref HEAD)
            if [ -z "$BRANCH" ] || [ "$BRANCH" == "HEAD" ]; then
                BRANCH="main"
            fi
            info "Algılanan dal: $BRANCH (grafik arayüz kipi)"
        fi
    fi

    if [[ "$BRANCH" != "main" && "$BRANCH" != "dev" ]]; then
        warn "'$BRANCH' dalına izin verilmiyor. main dalına dönülüyor."
        BRANCH="main"
    elif ! git -C "$BUNDLE_DIR" ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1; then
        warn "'$BRANCH' uzak dalı bulunamadı. main dalına dönülüyor."
        BRANCH="main"
    fi

    info "$BRANCH dalına geçiliyor..."
    git -C "$BUNDLE_DIR" checkout "$BRANCH" || die "$BRANCH dalına geçilemedi"

    info "$BRANCH için son değişiklikler çekiliyor..."
    git -C "$BUNDLE_DIR" pull origin "$BRANCH" || die "origin/$BRANCH dalından çekilemedi"

    if [[ -f "$BUNDLE_DIR/.gitmodules" ]]; then
        info "Alt modüller eşitleniyor..."
        prune_removed_submodules "$BUNDLE_DIR"
        git -C "$BUNDLE_DIR" submodule sync --recursive >/dev/null 2>&1 || true
        git -C "$BUNDLE_DIR" submodule update --init --recursive || \
            die "Alt modüller hazırlanamadı"
    fi

    if [ "$STASHED" -eq 1 ]; then
        echo
        warn "Temiz bir güncelleme için işlenmemiş yerel değişiklikleriniz git stash ile yedeklendi."
        warn "Geri almanız gerekirse daha sonra 'git stash pop' komutunu elle çalıştırabilirsiniz."
    fi
else
    warn "Bir git deposu değil. Kaynak kodu güncellemesi atlanıyor."
fi

section "Adım 2 - Temel Güncellemeler"

if [ ! -f "$BUNDLE_DIR/scripts/03-deploy-configs.sh" ] || [ ! -f "$BUNDLE_DIR/scripts/08-build-shell.sh" ]; then
    die "Kritik iç betikler $BUNDLE_DIR/scripts/ içinde eksik"
fi

if [ -f "$HOME/.config/caelestia-kde/install.env" ]; then
    set -a
    # shellcheck disable=SC1091
    . "$HOME/.config/caelestia-kde/install.env"
    set +a
fi

trap 'caelestia_stop_sudo_keepalive' EXIT

bash "$BUNDLE_DIR/scripts/03-deploy-configs.sh" || die "Yapılandırma dağıtımı başarısız oldu."

info "Caelestia kabuk arayüzü derleniyor..."
bash "$BUNDLE_DIR/scripts/08-build-shell.sh" || die "Kabuk derlemesi başarısız oldu."

info "Sistem ince ayarları yeniden uygulanıyor..."
bash "$BUNDLE_DIR/scripts/09-system-tweaks.sh" || warn "Sistem ince ayarları adımı hata bildirdi (önemli değil)."

caelestia_stop_sudo_keepalive

section "Güncelleme Başarıyla Tamamlandı"
echo
info "Temel kabuk ve köprü betikleri güncellendi."
info "KDE ile uyumlu kalması için sistem ince ayarları (OSD, masaüstleri, CLI yamaları) yeniden uygulandı."
echo
echo "Değişiklikleri uygulamak için köprü ve kabuk yeniden başlatılıyor..."

if command -v caelestia >/dev/null 2>&1; then
    CAELESTIA_BIN=$(command -v caelestia)
elif [[ -x "$HOME/.local/bin/caelestia" ]]; then
    CAELESTIA_BIN="$HOME/.local/bin/caelestia"
elif [[ -x "/usr/local/bin/caelestia" ]]; then
    CAELESTIA_BIN="/usr/local/bin/caelestia"
elif [[ -x "/usr/bin/caelestia" ]]; then
    CAELESTIA_BIN="/usr/bin/caelestia"
else
    CAELESTIA_BIN="caelestia"
fi

SHELL_IPC=""
if [[ -x "$HOME/.local/bin/caelestia-shell-ipc" ]]; then
    SHELL_IPC="$HOME/.local/bin/caelestia-shell-ipc"
fi

if "$CAELESTIA_BIN" shell -k 2>/dev/null; then
    : # CLI succeeded
elif [[ -n "$SHELL_IPC" ]] && "$SHELL_IPC" quit 2>/dev/null; then
    : # IPC wrapper succeeded
else
    pkill -f "quickshell.*caelestia/shell.qml" 2>/dev/null || true
fi

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia"
SCHEME_FILE="$STATE_DIR/scheme.json"

QUICKSHELL_PATH="$(command -v quickshell 2>/dev/null || command -v qs 2>/dev/null || echo quickshell)"
RESTART_SCRIPT="$BUNDLE_DIR/shell/scripts/restart_shell.sh"

if [[ -x "$RESTART_SCRIPT" ]] && bash "$RESTART_SCRIPT" 2>/dev/null; then
    : # Restarted via the KDE-managed autostart unit — env identical to login startup
elif [[ -n "$SHELL_IPC" ]]; then
    "$SHELL_IPC" start 2>/dev/null &
elif command -v systemd-run >/dev/null 2>&1; then
    systemd-run --user --quiet --collect --unit=caelestia-shell \
        --description="Caelestia Shell" \
        --setenv=QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml:$HOME/.config/quickshell/caelestia" \
        --setenv=CAELESTIA_LIB_DIR="$HOME/.local/lib/caelestia" \
        --setenv=QS_NO_RELOAD_POPUP=1 \
        --setenv=QS_DROP_EXPENSIVE_FONTS=1 \
        --setenv=QS_DISABLE_CRASH_HANDLER=1 \
        --setenv=QSG_RENDER_LOOP=threaded \
        --setenv=QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000 \
        --setenv=DISABLE_MANGOHUD=1 \
        -- "$QUICKSHELL_PATH" -n -p "$HOME/.config/quickshell/caelestia/shell.qml" &
else
    export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml:$HOME/.config/quickshell/caelestia"
    export CAELESTIA_LIB_DIR="$HOME/.local/lib/caelestia"
    export QS_NO_RELOAD_POPUP=1
    export QS_DROP_EXPENSIVE_FONTS=1
    export QS_DISABLE_CRASH_HANDLER=1
    export QSG_RENDER_LOOP=threaded
    export QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
    export DISABLE_MANGOHUD=1
    stdbuf -oL -eL "$QUICKSHELL_PATH" -n -p "$HOME/.config/quickshell/caelestia/shell.qml" >/dev/null 2>&1 &
fi

if ! wait_for_nonempty_file "$SCHEME_FILE" 15; then
    warn "Yeniden başlatılan kabuk $SCHEME_FILE dosyasını henüz yazmadı; kilit ekranı varsayılan renklerine dönebilir."
fi

echo "Kabuk başarıyla yeniden başlatıldı!"
echo
echo "Kabuk başlamazsa, kabuğun kendi kullandığı sarmalayıcıyla yeniden başlatın:"
echo "  bash \"\$HOME/.config/quickshell/caelestia/scripts/restart_shell.sh\""
echo "Günlükleri görmek için şunu çalıştırın: $CAELESTIA_BIN shell -l"
