#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"
# shellcheck source=scripts/lib/matugen.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/matugen.sh"
# shellcheck source=scripts/lib/skwd-wall.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/skwd-wall.sh"
# shellcheck source=scripts/lib/plasma-audio-visualizer.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/plasma-audio-visualizer.sh"

BUNDLE_DIR="${BUNDLE_DIR:?BUNDLE_DIR ayarlı değil}"

echo

info "konsave yedekleri için Python araçları denetleniyor"
if ! command -v python3 >/dev/null 2>&1 || ! python3 -m pip --version >/dev/null 2>&1; then
    if [[ "$BASE_DISTRO" == "arch" ]]; then
        caelestia_sudo pacman -S --needed --noconfirm python python-pip
    elif [[ "$BASE_DISTRO" == "fedora" ]]; then
        caelestia_sudo dnf install -y python3 python3-pip
    elif [[ "$BASE_DISTRO" == "debian" ]]; then
        caelestia_sudo apt-get update && caelestia_sudo apt-get install -y python3 python3-pip python3-venv
    else
        warn "Python araçlarının kurulumu için dağıtım belirlenemedi."
    fi
fi

echo
info "Palet oluşturucu denetleniyor"
if ensure_matugen; then
    ok "Palet oluşturucu hazır."
else
    warn "matugen kurulamadı: duvar kâğıtları ve şemalar palet oluşturamaz."
    info "  Arch:   sudo pacman -S matugen"
    info "  Fedora: sudo dnf copr enable avengemedia/danklinux && sudo dnf install matugen"
    info "  Debian: cargo install matugen (kurulum sizin için derler)"
fi

echo
info "Duvar kâğıdı seçici denetleniyor (skwd-wall)"
if ensure_skwd_wall; then
    ok "Duvar kâğıdı seçici hazır."
else
    warn "skwd-wall kurulamadı."
    info "  Arch:   yay -S skwd-wall-v2-bin skwd-lens-bin skwd-paper-plasma"
    info "  Fedora: sudo dnf copr enable piixini/skwd-wall-v2 && sudo dnf install skwd-wall-v2 skwd-lens skwd-paper-plasma"
fi

echo
info "Plasma ses görselleştiricisi denetleniyor"
if ensure_plasma_audio_visualizer; then
    ok "Ses görselleştiricisi hazır."
else
    warn "plasma-audio-visualizer kurulamadı."
    info "  Arch:   yay -S plasma6-applets-audio-visualizer"
    info "  Fedora: https://software.opensuse.org//download.html?project=home%3Aluisbocanegra&package=plasma-audio-visualizer"
fi

echo
ok "Paket kurulumu tamamlandı."
