#!/usr/bin/env bash
# Plasmyr, the KWin tiling suite (a Krohnkite fork with its own window decoration, effects
# and settings app). It is neither in a distro repository nor on the AUR and publishes no
# releases, so it is built from its repository: the whole suite as the plasmyr-git package
# on Arch, the tiling script alone elsewhere. The build itself lives in the shell's
# plasmyr_setup.sh, which Nexus runs too, so the installer and the shell build it one way.
# Callers source log.sh first.
if [[ -z "${CAELESTIA_PLASMYR_SOURCED:-}" ]]; then
CAELESTIA_PLASMYR_SOURCED=1

plasmyr_setup_script() {
    printf '%s\n' "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/shell/scripts/plasmyr_setup.sh"
}

# The tiling script, from the package or from a per-user build.
plasmyr_installed() {
    if command -v pacman >/dev/null 2>&1 && pacman -Q plasmyr-git >/dev/null 2>&1; then
        return 0
    fi
    [[ -f "/usr/share/kwin/scripts/plasmyr/metadata.json" ]] ||
    [[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/kwin/scripts/plasmyr/metadata.json" ]]
}

# The Plasmyr window decoration, which only the package carries.
plasmyr_decoration_installed() {
    local plugin_dir
    plugin_dir="$(qtpaths6 --plugin-dir 2>/dev/null || true)"
    [[ -n "$plugin_dir" && -f "$plugin_dir/org.kde.kdecoration3/org.kde.plasmyr.so" ]] ||
    [[ -f /usr/lib/qt6/plugins/org.kde.kdecoration3/org.kde.plasmyr.so ]] ||
    [[ -f /usr/lib64/qt6/plugins/org.kde.kdecoration3/org.kde.plasmyr.so ]] ||
    [[ -f /usr/local/lib/qt6/plugins/org.kde.kdecoration3/org.kde.plasmyr.so ]]
}

# Builds and installs Plasmyr unless it is already there. Returns non-zero when it did not
# land, so the caller can record the failure next to its own.
install_plasmyr() {
    local script
    script="$(plasmyr_setup_script)"

    if command -v pacman >/dev/null 2>&1 && pacman -Q plasmyr-git >/dev/null 2>&1; then
        skip "Plasmyr (plasmyr-git) is already installed."
        return 0
    fi
    if ! command -v pacman >/dev/null 2>&1 && plasmyr_installed; then
        skip "Plasmyr is already installed."
        return 0
    fi

    info "Building Plasmyr from https://github.com/mmerchin/hyprkite (this takes a few minutes)..."
    if bash "$script" --install-package; then
        ok "Plasmyr installed."
        return 0
    fi
    err "Failed to build or install Plasmyr."
    return 1
}

fi
