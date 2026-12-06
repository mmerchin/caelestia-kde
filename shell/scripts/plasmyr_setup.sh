#!/usr/bin/env bash
set -euo pipefail

# plasmyr_setup.sh - Install, update, and manage Plasmyr, the KWin tiling suite (a Krohnkite
# fork with its own window decoration, effects and settings app).
#
# Plasmyr publishes no releases and is not on the AUR. On Arch the whole suite is built from
# the PKGBUILD in its repository as the plasmyr-git package; elsewhere only the tiling script
# is built from source and installed into the user's KWin scripts with kpackagetool6.

PLASMYR_REPO_URL="https://github.com/mmerchin/hyprkite.git"
# The branch the suite is built from. plasmyr-git follows the head of the repository by
# design, so this names a branch rather than a tag; CAELESTIA_PLASMYR_REF picks another.
PLASMYR_REF="${CAELESTIA_PLASMYR_REF:-main}"
PLASMYR_PKGNAME="plasmyr-git"
PLASMYR_SCRIPT_ID="plasmyr"
# Upstream Krohnkite. Two tilers fighting over the same windows is never what anyone wants, so
# enabling Plasmyr always turns this one off.
KROHNKITE_SCRIPT_ID="krohnkite"

notify() {
    local title="$1"
    local message="$2"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Caelestia" "$title" "$message" || true
    fi
}

# Root for pacman, the same ladder the installer's caelestia_sudo climbs: an existing sudo
# timestamp, an askpass helper, a terminal, and polkit when the shell runs this headless.
run_as_root() {
    if [[ "$EUID" -eq 0 ]]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        sudo -n "$@"
    elif command -v sudo >/dev/null 2>&1 && [[ -n "${SUDO_ASKPASS:-}" && -x "${SUDO_ASKPASS}" ]]; then
        sudo -A "$@"
    elif command -v sudo >/dev/null 2>&1 && [[ -t 0 ]]; then
        sudo "$@"
    elif command -v pkexec >/dev/null 2>&1; then
        pkexec "$@"
    else
        echo "Hata: '$1' komutunu root olarak çalıştırmanın yolu yok (sudo, askpass ya da pkexec)." >&2
        return 1
    fi
}

is_arch() {
    command -v pacman >/dev/null 2>&1 && command -v makepkg >/dev/null 2>&1
}

package_installed() {
    command -v pacman >/dev/null 2>&1 && pacman -Q "$PLASMYR_PKGNAME" >/dev/null 2>&1
}

script_metadata_path() {
    local path=""
    if command -v kpackagetool6 >/dev/null 2>&1; then
        path="$(kpackagetool6 -t KWin/Script -s "$PLASMYR_SCRIPT_ID" 2>/dev/null |
            sed -n 's/^[^:]*:[[:space:]]*\(\/.*\)$/\1/p' | head -n1 || true)"
        if [[ -n "$path" && -f "${path%/}/metadata.json" ]]; then
            printf '%s\n' "${path%/}/metadata.json"
            return 0
        fi
    fi
    for path in "${XDG_DATA_HOME:-$HOME/.local/share}/kwin/scripts/$PLASMYR_SCRIPT_ID/metadata.json" \
        "/usr/share/kwin/scripts/$PLASMYR_SCRIPT_ID/metadata.json"; do
        if [[ -f "$path" ]]; then
            printf '%s\n' "$path"
            return 0
        fi
    done
    return 1
}

is_installed() {
    package_installed || script_metadata_path >/dev/null 2>&1
}

# A package's revision is the gSHA of its pkgver (0.9.11.1.r48.ge973d70-1); a script built
# from source carries it in its description, which build-kwinscript.sh writes as "(<rev>)".
get_installed_info() {
    local meta
    meta="$(script_metadata_path 2>/dev/null || true)"
    python3 - "$meta" "$(pacman -Q "$PLASMYR_PKGNAME" 2>/dev/null || true)" <<'PY'
import json, re, sys

meta, pkg = sys.argv[1], sys.argv[2]
version, rev = "", ""
if pkg:
    full = pkg.split()[-1]
    version = full.rsplit("-", 1)[0]
    m = re.search(r"\.g([0-9a-f]{7,40})", full)
    if m:
        rev = m.group(1)
if meta:
    try:
        with open(meta, encoding="utf-8") as f:
            plugin = json.load(f).get("KPlugin", {})
        if not version:
            version = plugin.get("Version", "").lstrip("v")
        if not rev:
            m = re.search(r"\(([0-9a-f]{7,40})\)", plugin.get("Description", ""))
            if m:
                rev = m.group(1)
    except Exception:
        pass
print(version)
print(rev)
PY
}

get_installed_version() {
    get_installed_info | sed -n 1p
}

fetch_latest_rev() {
    command -v git >/dev/null 2>&1 || return 0
    timeout 15 git ls-remote "$PLASMYR_REPO_URL" "refs/heads/$PLASMYR_REF" 2>/dev/null | cut -c1-7 || true
}

get_release_info() {
    local info installed rev latest
    info="$(get_installed_info)"
    installed="$(sed -n 1p <<< "$info")"
    rev="$(sed -n 2p <<< "$info")"
    latest="$(fetch_latest_rev)"
    python3 - "$installed" "$rev" "$latest" "$PLASMYR_REPO_URL" <<'PY'
import json, sys

installed, rev, latest, source = sys.argv[1:5]
# Only a known revision can be compared with the branch head: a script installed some
# other way says nothing about how old it is.
update = bool(installed and rev and latest and not latest.startswith(rev[:7]) and not rev.startswith(latest))
print(json.dumps({
    "installed": installed,
    "installed_rev": rev,
    "latest": latest,
    "update_available": update,
    "source": source,
}))
PY
}

clone_repo() {
    local dest="$1"
    # The full history (without blobs) is kept so git describe can name the version.
    git clone --quiet --filter=blob:none --branch "$PLASMYR_REF" -- "$PLASMYR_REPO_URL" "$dest"
}

# Arch: the whole suite as plasmyr-git. Build and run dependencies come from pacman first,
# makepkg builds as this user, and only the finished package is handed to pacman as root.
install_package_arch() {
    local tmpdir status=0
    tmpdir="$(mktemp -d)"
    build_package_arch "$tmpdir" || status=$?
    rm -rf "$tmpdir"
    return "$status"
}

build_package_arch() {
    local tmpdir="$1" deps=() pkgs=()
    clone_repo "$tmpdir/src" || return 1
    mkdir -p "$tmpdir/build" "$tmpdir/out" || return 1
    cp "$tmpdir/src/packaging/aur/PKGBUILD" "$tmpdir/build/PKGBUILD" || return 1

    mapfile -t deps < <(cd "$tmpdir/build" && makepkg --printsrcinfo |
        sed -n 's/^[[:space:]]*\(make\)\{0,1\}depends = \([^<>=[:space:]]*\).*/\2/p' | sort -u)
    if (( ${#deps[@]} > 0 )); then
        run_as_root pacman -S --needed --noconfirm "${deps[@]}" || return 1
    fi

    (cd "$tmpdir/build" && PKGDEST="$tmpdir/out" makepkg --noconfirm --cleanbuild --force) || return 1
    mapfile -t pkgs < <(find "$tmpdir/out" -maxdepth 1 -name "$PLASMYR_PKGNAME-*.pkg.tar*" ! -name '*.sig')
    if (( ${#pkgs[@]} == 0 )); then
        echo "Hata: makepkg hiçbir $PLASMYR_PKGNAME paketi üretmedi." >&2
        return 1
    fi
    run_as_root pacman -U --noconfirm "${pkgs[@]}"
}

# Everywhere else: only the tiling script, built the way the PKGBUILD builds it and
# installed into this user's KWin scripts.
install_kwinscript_from_source() {
    local tmpdir tool status=0
    for tool in git npm kpackagetool6; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "Hata: Plasmyr’ı derlemek için $tool gerekli." >&2
            return 1
        fi
    done
    tmpdir="$(mktemp -d)"
    build_kwinscript "$tmpdir" || status=$?
    rm -rf "$tmpdir"
    return "$status"
}

build_kwinscript() {
    local tmpdir="$1" src ver
    src="$tmpdir/src"
    clone_repo "$src" || return 1
    (cd "$src" && npm ci --no-audit --no-fund && npm run tsc) || return 1
    ver="$(git -C "$src" describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
    (cd "$src" && sh tools/build-kwinscript.sh build/kwinscript "${ver:-0.0.0}" "$(git rev-parse --short HEAD)") || return 1
    if kpackagetool6 -t KWin/Script -s "$PLASMYR_SCRIPT_ID" >/dev/null 2>&1; then
        kpackagetool6 -t KWin/Script -u "$src/build/kwinscript"
    else
        kpackagetool6 -t KWin/Script -i "$src/build/kwinscript"
    fi
}

install_package() {
    if is_arch; then
        install_package_arch
    else
        install_kwinscript_from_source
    fi
}

reconfigure_kwin() {
    qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
}

do_enable() {
    qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$KROHNKITE_SCRIPT_ID" 2>/dev/null || true
    kwriteconfig6 --file kwinrc --group "Plugins" --key "${KROHNKITE_SCRIPT_ID}Enabled" "false" 2>/dev/null || true
    kwriteconfig6 --file kwinrc --group "Plugins" --key "${PLASMYR_SCRIPT_ID}Enabled" "true" 2>/dev/null || true
    reconfigure_kwin
}

do_install() {
    notify "Plasmyr kuruluyor..." "Plasmyr kaynaktan derleniyor. Bu birkaç dakika sürebilir."
    if install_package; then
        do_enable
        notify "Kurulum Tamamlandı" "Plasmyr başarıyla kuruldu."
        return 0
    fi
    notify "Kurulum Başarısız" "Plasmyr derlenemedi ya da kurulamadı. Ayrıntılar için Caelestia kurulum betiğini çalıştırın."
    return 1
}

do_update() {
    local latest
    latest="$(fetch_latest_rev)"
    notify "Plasmyr güncelleniyor..." "${latest:-En son} sürümü derleniyor..."
    if install_package; then
        qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$PLASMYR_SCRIPT_ID" 2>/dev/null || true
        do_enable
        notify "Plasmyr Güncellendi" "${latest:-En son} sürümüne güncellendi."
        return 0
    fi
    notify "Güncelleme Başarısız" "Plasmyr derlenemedi ya da kurulamadı. Lütfen yeniden deneyin."
    return 1
}

do_disable() {
    qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut "PlasmyrFloatAll" 2>/dev/null || true
    sleep 0.1
    qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$PLASMYR_SCRIPT_ID" 2>/dev/null || true
    kwriteconfig6 --file kwinrc --group "Plugins" --key "${PLASMYR_SCRIPT_ID}Enabled" "false" 2>/dev/null || true
    reconfigure_kwin
}

main() {
    local mode="${1:-}"

    case "$mode" in
        --status|--check|--check-update)
            get_release_info
            ;;
        --installed-version)
            get_installed_version
            ;;
        --latest-version)
            fetch_latest_rev
            ;;
        --install)
            if ! is_installed; then
                do_install
            else
                do_enable
            fi
            ;;
        --install-package)
            # The installer's entry point: install or update, but leave kwinrc alone.
            if package_installed || { ! is_arch && is_installed; }; then
                echo "Plasmyr zaten kurulu."
            else
                install_package
            fi
            ;;
        --force-install)
            do_install
            ;;
        --update)
            do_update
            ;;
        --enable)
            do_enable
            ;;
        --disable)
            do_disable
            ;;
        -h|--help)
            echo "Kullanım: plasmyr_setup.sh [--status|--check-update|--install|--install-package|--update|--enable|--disable]"
            ;;
        *)
            if ! is_installed; then
                do_install
            else
                if get_release_info | grep -q '"update_available": true'; then
                    do_update
                else
                    echo "Plasmyr güncel."
                fi
            fi
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
