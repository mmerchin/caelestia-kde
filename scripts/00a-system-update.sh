#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"

kwin_session_identity() {
    local pid
    pid="$(pgrep -x kwin_wayland 2>/dev/null | head -n1 || true)"
    [[ -n "$pid" ]] || pid="$(pgrep -x kwin_x11 2>/dev/null | head -n1 || true)"
    [[ -n "$pid" ]] || return 1
    printf '%s %s\n' "$pid" "$(awk '{print $22}' "/proc/$pid/stat" 2>/dev/null || echo '?')"
}

STALE_SESSION_STAMP="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/stale-session"

if [[ -f "$STALE_SESSION_STAMP" ]]; then
    if [[ "$(cat "$STALE_SESSION_STAMP" 2>/dev/null)" == "$(kwin_session_identity 2>/dev/null)" ]]; then
        err "Bu Plasma oturumu son KWin/Qt yükseltmesinden önce başlatılmış. Oturumu kapatıp"
        err "yeniden açın (ya da yeniden başlatın), sonra kurulumu tekrar çalıştırın."
        exit 1
    fi
    rm -f "$STALE_SESSION_STAMP"
fi

if [[ "${SKIP_SYSTEM_UPDATE:-false}" == "true" ]]; then
    info "Tam sistem güncellemesi atlanıyor (SKIP_SYSTEM_UPDATE=true)."
    exit 0
fi

SESSION_PACKAGES=(kwin plasma-workspace libplasma qt6-base qt6-declarative)

session_package_versions() {
    local pkg
    for pkg in "${SESSION_PACKAGES[@]}"; do
        pacman -Q "$pkg" 2>/dev/null || printf '%s not-installed\n' "$pkg"
    done
}

if [[ "${BASE_DISTRO:-unknown}" == "arch" ]]; then
    versions_before="$(session_package_versions)"
    if [[ -n "${CONFIRM_ARG:-}" ]]; then
        caelestia_sudo pacman -Syu --noconfirm
    else
        caelestia_sudo pacman -Syu
    fi

    if [[ "$(session_package_versions)" != "$versions_before" ]]; then
        err "Yükseltme, çalışan oturumun hâlâ bellekte tuttuğu paketleri değiştirdi:"
        diff <(printf '%s\n' "$versions_before") <(session_package_versions) \
            | grep -E '^[<>]' | sed 's/^</  [ERR]   eski /; s/^>/  [ERR]   yeni /' >&2 || true
        err "Caelestia KWin eklentisini şimdi derleyip yüklemek, çalışan KWin hâlâ eski"
        err "kitaplıkları kullanırken onu yenilerine bağlar; bu da sonradan yükseltmeyle"
        err "ilgisiz görünen hatalara yol açar."
        err "Kurulumdan çıkın, oturumu kapatıp yeniden açın (ya da yeniden başlatın) ve"
        err "tekrar çalıştırın - yükseltme zaten uygulandı, ikinci çalıştırma kalan adımlarla sürer."
        if identity="$(kwin_session_identity 2>/dev/null)" && [[ -n "$identity" ]]; then
            mkdir -p "$(dirname "$STALE_SESSION_STAMP")"
            printf '%s\n' "$identity" > "$STALE_SESSION_STAMP"
        fi
        exit 1
    fi
elif [[ "${BASE_DISTRO:-unknown}" == "fedora" ]]; then
    if [[ -n "${CONFIRM_ARG:-}" ]]; then
        caelestia_sudo dnf upgrade --refresh -y
    else
        caelestia_sudo dnf upgrade --refresh
    fi
elif [[ "${BASE_DISTRO:-unknown}" == "debian" ]]; then
    if [[ -n "${CONFIRM_ARG:-}" ]]; then
        caelestia_sudo apt-get update && caelestia_sudo apt-get upgrade -y
    else
        caelestia_sudo apt-get update && caelestia_sudo apt-get upgrade
    fi
else
    warn "Dağıtım doğru ayarlanmamış, sistem güncellemesi atlanıyor."
fi
