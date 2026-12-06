#!/usr/bin/env bash

set -uo pipefail

# shellcheck source=scripts/lib/log.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/log.sh"
# shellcheck source=scripts/lib/toolchain.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/toolchain.sh"
# shellcheck source=scripts/lib/privileges.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/packages.sh"
# shellcheck source=scripts/lib/darkly.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/darkly.sh"
# shellcheck source=scripts/lib/plasmyr.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/plasmyr.sh"
# shellcheck source=scripts/lib/install-fs.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/install-fs.sh"
# shellcheck source=scripts/lib/skwd-wall.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/skwd-wall.sh"
# shellcheck source=scripts/lib/plasma-audio-visualizer.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}/scripts/lib/plasma-audio-visualizer.sh"

info "Arch paketleri kuruluyor..."

INSTALL_FISH="${INSTALL_FISH:-true}"
INSTALL_PAPIRUS="${INSTALL_PAPIRUS:-true}"
INSTALL_DARKLY="${INSTALL_DARKLY:-true}"
INSTALL_PLASMYR="${INSTALL_PLASMYR:-true}"

if ! command -v yay >/dev/null 2>&1; then
    info "yay bulunamadı - kuruluyor..."
    caelestia_sudo pacman -S --needed --noconfirm base-devel git || true
    tmpdir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmpdir"
    (
        cd "$tmpdir" || exit 1
        makepkg -si --noconfirm
    )
    rm -rf "$tmpdir"
fi

PACKAGE_GROUP="${PACKAGE_GROUP:-all}"

CORE_PACKAGES=(
    cmake ninja ccache qt6-tools extra-cmake-modules gcc-libs glibc rsync

    wl-clipboard cliphist wl-clip-persist inotify-tools app2unit wireplumber trash-cli jq

    aubio lm_sensors libpipewire pulseaudio-qt libpulse fftw

    qt6-base qt6-declarative qt6-wayland qt6-shadertools qt6-svg
    qt6-multimedia qt6-5compat qt6-imageformats

    kglobalaccel kglobalacceld kguiaddons kwindowsystem
    kcoreaddons kconfig networkmanager-qt kpipewire kwin

    krunner baloo

    ffmpeg libqalculate libsecret ksshaskpass libx11 vulkan-headers

    protobuf openssl avahi
)

SHELL_PACKAGES=(
    quickshell matugen python
    skwd-wall-v2-bin skwd-lens-bin skwd-paper-plasma
    plasma6-applets-audio-visualizer
    foot eza fastfetch starship btop bash
    pciutils
)

THEME_PACKAGES=(
    adw-gtk-theme ttf-jetbrains-mono-nerd ttf-material-symbols-variable
    ttf-rubik-vf ttf-cascadia-code-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji
)

UTILITY_PACKAGES=(
    fuzzel swappy ddcutil networkmanager iw imagemagick tesseract tesseract-data-eng
    satty spectacle gpu-screen-recorder slurp grim brightnessctl power-profiles-daemon
    xdg-utils sassc bat ripgrep lazygit xdg-user-dirs
    print-manager plasma-keyboard
)

PACKAGES=()
case "$PACKAGE_GROUP" in
    core)   PACKAGES=("${CORE_PACKAGES[@]}") ;;
    shell)  PACKAGES=("${SHELL_PACKAGES[@]}") ;;
    themes) PACKAGES=("${THEME_PACKAGES[@]}") ;;
    utils)  PACKAGES=("${UTILITY_PACKAGES[@]}") ;;
    all|*)  PACKAGES=("${CORE_PACKAGES[@]}" "${SHELL_PACKAGES[@]}" "${THEME_PACKAGES[@]}" "${UTILITY_PACKAGES[@]}") ;;
esac

if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "shell" ]]; then
    if [[ "$INSTALL_FISH" == "true" ]]; then
        PACKAGES+=(fish)
    else
        info "Kullanıcı tercihiyle Fish kurulumu atlanıyor."
    fi
fi

if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "themes" ]]; then
    if [[ "$INSTALL_PAPIRUS" == "true" ]]; then
        PACKAGES+=(papirus-icon-theme)
    else
        info "Kullanıcı tercihiyle Papirus simge teması kurulumu atlanıyor."
    fi
fi

if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "core" ]]; then
    if cava_sdk_installed || install_cava_sdk arch; then
        info "CAVA SDK hazır."
    else
        PACKAGES+=(libcava)
    fi
fi
if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "themes" ]]; then
    if [[ "$INSTALL_DARKLY" == "true" ]]; then
        PACKAGES+=(darkly-bin)
    else
        info "Kullanıcı tercihiyle Darkly paket kurulumu atlanıyor."
    fi
fi

if grep -q '^\[caelestia-bin\]' /etc/pacman.conf 2>/dev/null; then
    info "pacman.conf içindeki eski caelestia-bin depo girdisi kaldırılıyor..."
    caelestia_sudo sed -i '/^\[caelestia-bin\]/,/^$/d' /etc/pacman.conf
fi

info "Paketler kuruluyor (grup: $PACKAGE_GROUP)..."
FAILED_PKGS=()

SOURCE_BUILD_REPOS=(
    "ttf-rubik-vf        https://github.com/googlefonts/rubik"
    "app2unit            https://github.com/Vladimir-csp/app2unit"
)

source_repo_for() {
    local name="$1" entry pkg url
    for entry in "${SOURCE_BUILD_REPOS[@]}"; do
        read -r pkg url <<<"$entry"
        if [[ "$pkg" == "$name" ]]; then
            echo "$url"
            return 0
        fi
    done
    echo ""
    return 1
}

build_from_source() {
    local pkg="$1" repo="$2" tmpdir
    tmpdir="$(mktemp -d)"
    if ! git clone --depth 1 "$repo" "$tmpdir"; then
        err "$pkg kaynağı $repo üzerinden klonlanamadı."
        rm -rf "$tmpdir"
        return 1
    fi
    (
        cd "$tmpdir" || exit 1
        if [ -f "meson.build" ]; then
            meson setup build && meson compile -C build && install_staged_tree / meson install -C build
        elif [ -f "CMakeLists.txt" ]; then
            cmake -B build && cmake --build build && install_staged_tree / cmake --install build
        elif [ -x "autogen.sh" ] || [ -f "configure.ac" ] || [ -f "configure" ]; then
            if [ -x "autogen.sh" ]; then ./autogen.sh; fi
            ./configure && make && install_staged_tree / make install
        elif [ -f "Makefile" ] || [ -f "makefile" ] || [ -f "GNUmakefile" ]; then
            make && install_staged_tree / make install
        else
            err "$pkg için tanınan bir derleme sistemi yok; kaynaktan derleme atlanıyor."
            exit 1
        fi
    ) || {
        err "$pkg için elle derleme başarısız oldu."
        rm -rf "$tmpdir"
        return 1
    }
    rm -rf "$tmpdir"
    return 0
}

mapfile -t MISSING_PKGS < <(filter_missing "${PACKAGES[@]}")

if (( ${#MISSING_PKGS[@]} > 0 )); then
    if ! yay -S --needed --noconfirm "${MISSING_PKGS[@]}"; then
        info "Toplu kurulumda hatalar oldu. Tek tek yeniden deneniyor..."
        for pkg in "${MISSING_PKGS[@]}"; do
            if package_present "$pkg"; then
                continue
            fi
            if ! yay -S --needed --noconfirm "$pkg"; then
                info "yay $pkg paketini kuramadı. AUR üzerinden elle derleme deneniyor..."
                _built=no
                tmpdir="$(mktemp -d)"
                if git clone --depth 1 "https://aur.archlinux.org/${pkg}.git" "$tmpdir"; then
                    (
                        cd "$tmpdir" || exit 1
                        makepkg -si --noconfirm
                    ) && _built=yes || {
                        err "$pkg için AUR üzerinden elle derleme başarısız oldu."
                    }
                else
                    err "$pkg için AUR deposu getirilemedi."
                fi
                rm -rf "$tmpdir"

                if [[ "$_built" != "yes" ]]; then
                    repo="$(source_repo_for "$pkg")"
                    if [[ -n "$repo" ]]; then
                        info "$pkg kaynaktan derleniyor ($repo)..."
                        if build_from_source "$pkg" "$repo"; then
                            info "$pkg kaynaktan derlendi."
                        else
                            FAILED_PKGS+=("$pkg")
                        fi
                    else
                        err "$pkg için kaynak depo eşlemesi yok."
                        FAILED_PKGS+=("$pkg")
                    fi
                fi
            fi
        done
    fi
else
    info "$PACKAGE_GROUP grubu için istenen tüm paketler zaten kurulu."
fi

if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "themes" ]]; then
    if [[ "$INSTALL_DARKLY" == "true" ]]; then
        if ! darkly_gtk_installed; then
            info "Darkly GTK teması kuruluyor..."
            yay -S --needed --noconfirm sassc >/dev/null 2>&1 || caelestia_sudo pacman -S --needed --noconfirm sassc >/dev/null 2>&1 || true
            install_darkly_gtk_theme || FAILED_PKGS+=("darkly-gtk")
        fi
    else
        info "Kullanıcı tercihiyle Darkly GTK teması atlanıyor."
    fi
fi

if [[ "$PACKAGE_GROUP" == "all" || "$PACKAGE_GROUP" == "themes" ]]; then
    if [[ "$INSTALL_PLASMYR" == "true" ]]; then
        # plasmyr-git is built from the PKGBUILD in its repository; it is not on the AUR.
        install_plasmyr || FAILED_PKGS+=("plasmyr-git")
    else
        info "Kullanıcı tercihiyle Plasmyr kurulumu atlanıyor."
    fi
fi

if command -v xdg-user-dirs-update >/dev/null 2>&1; then
    xdg-user-dirs-update || true
fi

if command -v sassc >/dev/null 2>&1 && ! command -v sass >/dev/null 2>&1; then
    caelestia_sudo ln -sf /usr/bin/sassc /usr/local/bin/sass || true
fi

if [ ${#FAILED_PKGS[@]} -ne 0 ]; then
    mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde"
    err "Şu paketler kurulamadı:"
    for pkg in "${FAILED_PKGS[@]}"; do
        err "  - $pkg"
        echo "$pkg" >> "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/failed_packages.txt"
    done
fi

info "Arch paket kurulumu tamamlandı."
