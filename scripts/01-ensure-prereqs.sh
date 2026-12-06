#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"

if [[ "$BASE_DISTRO" == "arch" ]]; then
    ensure_yay() {
        if command -v yay >/dev/null 2>&1; then
            ok "yay zaten kurulu."
            return 0
        fi

        info "yay bulunamadı, kuruluyor..."

        if ! command -v pacman >/dev/null 2>&1; then
            die "pacman bulunamadı. Bu kurulum Arch Linux gerektirir."
        fi

        caelestia_sudo pacman -S --needed --noconfirm base-devel git

        local tmpdir
        tmpdir="$(mktemp -d)"
        git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmpdir"
        (
            cd "$tmpdir" || exit 1
            makepkg -si --noconfirm
        )
        rm -rf "$tmpdir"
        ok "yay kuruldu."
    }

    ensure_yay

    info "makepkg derlemeleri için ccache etkinleştiriliyor (AUR yeniden derlemelerini önbelleğe alır)..."
    if ! command -v ccache >/dev/null 2>&1; then
        info "ccache bulunamadı, kuruluyor..."
        caelestia_sudo pacman -S --needed --noconfirm ccache
    fi
    if [[ -f /etc/makepkg.conf ]] && grep -q '!ccache' /etc/makepkg.conf; then
        info "/etc/makepkg.conf içinde ccache etkinleştiriliyor (sistem geneli makepkg ayarı)..."
        mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/caelestia"
        touch "${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/ccache-enabled"
        caelestia_sudo sed -i 's/!ccache/ccache/' /etc/makepkg.conf
    fi
    ok "makepkg ccache yapılandırıldı."

    info "yay için sudo döngüsü ayarlanıyor ve etkileşimli menüler kapatılıyor..."
    yay -Y --sudoloop --nocleanmenu --nodiffmenu --save 2>/dev/null || true
    ok "yay yapılandırıldı."

elif [[ "$BASE_DISTRO" == "fedora" ]]; then
    info "Fedora ön gereksinimleri denetleniyor (dnf, yq, createrepo_c, jq)..."

    if ! command -v dnf >/dev/null 2>&1; then
        die "dnf bulunamadı. Bu kurulum Fedora 42 ya da sonrasını gerektirir."
    fi

    if command -v yq >/dev/null 2>&1 && command -v createrepo_c >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        ok "Ön gereksinimler zaten kurulu."
    else
        info "Eksik ön gereksinimler kuruluyor..."
        caelestia_sudo dnf install -y yq createrepo_c jq
        ok "Ön gereksinimler kuruldu."
    fi
elif [[ "$BASE_DISTRO" == "debian" ]]; then
    info "Debian ön gereksinimleri denetleniyor (apt-get, yq, jq, build-essential)..."

    if ! command -v apt-get >/dev/null 2>&1; then
        die "apt-get bulunamadı. Bu kurulum Debian tabanlı bir dağıtım gerektirir."
    fi

    if command -v yq >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 && command -v g++ >/dev/null 2>&1; then
        ok "Ön gereksinimler zaten kurulu."
    else
        info "Eksik ön gereksinimler kuruluyor..."
        caelestia_sudo apt-get update
        caelestia_sudo apt-get install -y yq jq build-essential git curl
        ok "Ön gereksinimler kuruldu."
    fi
fi
