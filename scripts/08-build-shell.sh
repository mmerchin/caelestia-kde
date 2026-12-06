#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/install-kind.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/install-fs.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/download.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/toolchain.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/update-state.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/sddm-lock.sh"

export BUNDLE_DIR="${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SHELL_DIR="$BUNDLE_DIR/shell"

write_shell_environment() {
    local env_d="$HOME/.config/environment.d"
    local plasma_env_d="$HOME/.config/plasma-workspace/env"
    local rc

    info "Kabuk ortamı yazılıyor: $env_d/caelestia.conf"
    mkdir -p "$env_d"
    cat > "$env_d/caelestia.conf" << EOF
# Written by Caelestia. Read by systemd for every session process and by the
# user manager the shell's unit runs under.
QML2_IMPORT_PATH=$(install_qml_import_path)
CAELESTIA_LIB_DIR=$(install_lib_dir)
CAELESTIA_BIN_DIR=$(install_bin_dir)
CAELESTIA_SHELL_CONFIG=$(install_shell_config)
EOF
    ok "Kabuk ortamı yazıldı."

    info "Plasma oturum ortamı yazılıyor: $plasma_env_d/caelestia.sh"
    mkdir -p "$plasma_env_d"
    cat > "$plasma_env_d/caelestia.sh" << EOF
#!/bin/sh
# Written by Caelestia. Sourced by KDE Plasma during session startup for KWin,
# kscreenlocker_greet, and graphical session processes.
#
# The command directory goes on PATH because a checkout's command lives in
# ~/.local/bin, which a session does not carry on every distribution: without
# this, a terminal here cannot run caelestia update by name. A package's
# /usr/bin is already on PATH, so this only matters for a checkout.
export PATH="$(install_bin_dir)\${PATH:+:\$PATH}"
export QML2_IMPORT_PATH="$(install_qml_import_path)\${QML2_IMPORT_PATH:+:\$QML2_IMPORT_PATH}"
export CAELESTIA_LIB_DIR="$(install_lib_dir)"
export CAELESTIA_BIN_DIR="$(install_bin_dir)"
export CAELESTIA_SHELL_CONFIG="$(install_shell_config)"
EOF
    chmod +x "$plasma_env_d/caelestia.sh"
    ok "Plasma oturum ortamı yazıldı."

    for rc in "$HOME/.bashrc" "$HOME/.config/fish/config.fish" "$HOME/.zshrc"; do
        [[ -f "$rc" ]] || continue
        if grep -q 'CAELESTIA_LIB_DIR\|QML2_IMPORT_PATH.*caelestia' "$rc"; then
            sed -i '/CAELESTIA_LIB_DIR/d; /QML2_IMPORT_PATH.*caelestia/d' "$rc"
            info "Caelestia ortam satırları ${rc##*/} dosyasından kaldırıldı"
        fi
    done
}

packaged_shell_setup() {
    write_shell_environment

    skip "Derlenecek bir şey yok: kabuk ağacı pakete ait."
}

if install_is_packaged; then
    packaged_shell_setup
    exit 0
fi


if command -v ninja >/dev/null 2>&1; then
    CMAKE_GENERATOR="Ninja"
else
    warn "ninja bulunamadı; Unix Makefiles kullanılıyor (derlemeler daha yavaş olacak)."
    CMAKE_GENERATOR="Unix Makefiles"
fi

caelestia_toolchain_stamp() {
    local cmake_ver qt_ver cava
    cmake_ver="$(cmake --version | head -n1 | grep -oE '[0-9]+\.[0-9]+' | head -n1)"
    qt_ver="$(pkg-config --modversion Qt6Core 2>/dev/null | grep -oE '^[0-9]+\.[0-9]+' || true)"
    cava="$(cava_state)"
    printf 'bundle:%s cmake:%s qt6core:%s gen:%s cava:%s\n' "$BUNDLE_DIR" "$cmake_ver" "$qt_ver" "$CMAKE_GENERATOR" "$cava"
}

caelestia_normalise_stamp() {
    sed -E -e 's/cmake version //' -e 's/([0-9]+\.[0-9]+)\.[0-9]+/\1/g'
}

prepare_build_dir() {
    local dir="$1"
    if [[ -f "$dir/CMakeCache.txt" && -f "$dir/.caelestia_toolchain_stamp" ]] \
        && [[ "$(caelestia_normalise_stamp < "$dir/.caelestia_toolchain_stamp")" \
            == "$(caelestia_toolchain_stamp | caelestia_normalise_stamp)" ]]; then
        return 0
    fi
    rm -rf "$dir"
    mkdir -p "$dir"
    caelestia_toolchain_stamp > "$dir/.caelestia_toolchain_stamp"
}

show_build_errors() {
    local log="$1"
    grep -E 'error:|FAILED:|ninja: build stopped|CMake Error|make(\[[0-9]+\])?: \*\*\*|undefined reference|ld: ' "$log" || true
    echo "----- $log dosyasının son 20 satırı -----"
    tail -n 20 "$log"
}

BUILD_JOBS="${CAELESTIA_BUILD_JOBS:-}"
if [[ -z "$BUILD_JOBS" ]]; then
    BUILD_JOBS=$(( $(nproc 2>/dev/null || echo 2) - 1 ))
    if [[ $BUILD_JOBS -lt 1 ]]; then
        BUILD_JOBS=1
    fi
fi

BUILD_LOAD="$(nproc 2>/dev/null || echo 2)"

caelestia_build() {
    if command -v nice >/dev/null 2>&1; then
        nice -n 10 "$@"
    else
        "$@"
    fi
}

cleanup_legacy_lockscreen() {
    if command -v kpackagetool6 >/dev/null 2>&1; then
        kpackagetool6 -t Plasma/Wallpaper -r net.dosowisko.PlasmaApplicationWallpaper >/dev/null 2>&1 || true
    fi
    rm -rf "$HOME/.local/share/plasma/wallpapers/net.dosowisko.PlasmaApplicationWallpaper" 2>/dev/null || true
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/wallpaper-plugin-installed" 2>/dev/null || true

    if command -v kwriteconfig6 >/dev/null 2>&1; then
        kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin "org.kde.image" 2>/dev/null || true
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group net.dosowisko.PlasmaApplicationWallpaper --group General --key command --delete 2>/dev/null || true
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group net.dosowisko.PlasmaApplicationWallpaper --group General --key fps --delete 2>/dev/null || true
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key alwaysShowClock --delete 2>/dev/null || true
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key showMediaControls --delete 2>/dev/null || true
        kwriteconfig6 --file kscreenlockerrc --group "Greeter" --key "Theme" --delete 2>/dev/null || true
    fi
}

# The shell used to load every font under `assets/fonts`, so an install can hold two copies
# of them: the tree's own, which the CMake install puts in the config directory and never
# deletes files from, and the copy the 12-fetch-assets.sh step (since removed) downloaded
# into the user's asset directory. Nothing reads either directory now, and the two together
# are about 600 MiB on a machine that has both. Only what those two mechanisms could have
# put there is removed; anything the user added themselves stays.
#
# A package's tree lives under /etc and belongs to pacman, which drops the fonts with the
# upgrade that removes them from the package, so install_shell_config() resolves to the
# package's path there and the packaged half returns before this runs anyway.
cleanup_legacy_fonts() {
    local -a roots=(
        "$(dirname -- "$(install_shell_config)")/assets/fonts"
        "${XDG_DATA_HOME:-$HOME/.local/share}/caelestia/assets/fonts"
    )
    local -a removed
    local root entry

    for root in "${roots[@]}"; do
        [[ -d "$root" ]] || continue

        removed=()
        for entry in SF-Pro SF-Mono google-sans-flex; do
            if [[ -e "$root/$entry" ]]; then
                rm -rf "${root:?}/$entry"
                removed+=("$entry")
            fi
        done

        # The download copied the tree's own three-line README along with the fonts, and it
        # describes a directory nothing reads now. Only that exact text is removed.
        if [[ "$(head -n 1 "$root/README.md" 2>/dev/null || true)" == "# Fonts" ]]; then
            rm -f "$root/README.md"
        fi

        rmdir "$root" 2>/dev/null || true

        if [[ ${#removed[@]} -gt 0 ]]; then
            ok "Eski bir kurulumun $root içinde bıraktığı yazı tipleri temizlendi (${removed[*]}); kabuk artık bunları yüklemiyor."
        fi
    done
}

SHELL_PRUNE_KEEP=(
    shell.json
    .current_commit
    .current_version
    .update_branch
    .checkout
    assets/fonts
    assets/icons/yet-another-monochrome-icon-set
)

prune_deployed_shell() {
    local listing="$1" prefix="$2"
    local root pruned
    local -a removed=()

    root="$(dirname -- "$(install_shell_config)")"

    pruned="$(prune_install_root "$root" "$listing" "$prefix" "${SHELL_PRUNE_KEEP[@]}")" \
        || warn "Eski bir sürümün $root içinde bıraktığı her şey kaldırılamadı."

    [[ -n "$pruned" ]] || return 0
    mapfile -t removed <<< "$pruned"

    ok "Yeni sürümde artık bulunmayan ${#removed[@]} yol kaldırıldı."
    printf '     %s\n' "${removed[@]:0:5}"
    if [[ ${#removed[@]} -gt 5 ]]; then
        printf '     ... ve %s tane daha\n' "$(( ${#removed[@]} - 5 ))"
    fi
}

install_lockscreen_greeter() {
    local src="$BUNDLE_DIR/src/kde/shells/caelestia.desktop"
    local dest="$HOME/.local/share/plasma/shells/caelestia.desktop"

    if [[ ! -d "$src" ]]; then
        warn "Caelestia kilit ekranı karşılayıcı kaynağı bulunamadı: $src"
        return 1
    fi

    info "Caelestia kilit ekranı karşılayıcısı kuruluyor."
    if ! atomic_replace_tree "$src" "$dest" metadata.json; then
        warn "Caelestia kilit ekranı karşılayıcısı $dest konumuna kurulamadı"
        return 1
    fi

    ok "Caelestia kilit ekranı karşılayıcısı kuruldu."
}

configure_lockscreen_greeter() {
    if ! command -v kwriteconfig6 >/dev/null 2>&1; then
        warn "KDE yapılandırma araçları (kwriteconfig6) bulunamadı. KDE kilit ekranı yapılandırması atlanıyor."
        return 1
    fi

    local shell_pkg="$HOME/.local/share/plasma/shells/caelestia.desktop"
    if [[ ! -d "$shell_pkg" || ! -f "$shell_pkg/metadata.json" ]]; then
        warn "Caelestia kilit ekranı kabuk paketi $shell_pkg konumunda bulunamadı. Oturumun kilitli kalmaması için kilit ekranı yapılandırması atlanıyor."
        return 1
    fi

    if kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop" 2>/dev/null; then
        ok "KDE kilit ekranı Caelestia karşılayıcısını kullanacak şekilde yapılandırıldı."
    else
        warn "KDE kilit ekranı yapılandırması uygulanamadı."
        return 1
    fi
}

sparsify_checkout_paths() {
    local rule path sparse_file

    for rule in "$@"; do
        path="${rule%/}"
        [[ -e "$BUNDLE_DIR/$path" ]] && continue

        (
            cd "$BUNDLE_DIR" || exit 0
            sparse_file="$(git rev-parse --git-path info/sparse-checkout 2>/dev/null || true)"
            [[ -n "$sparse_file" && -f "$sparse_file" ]] || exit 0

            grep -q "^$rule" "$sparse_file" 2>/dev/null || echo "$rule" >> "$sparse_file"
            git read-tree -mu HEAD 2>/dev/null ||
                git checkout HEAD -- "$path" 2>/dev/null || true
        )
    done
    return 0
}

CCACHE_DIR="${CCACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/ccache}"
export CCACHE_DIR
mkdir -p "$CCACHE_DIR"
if command -v ccache >/dev/null 2>&1; then
    ccache --max-size 8G >/dev/null 2>&1 || true
fi


if [[ "${CAELESTIA_SETUP_RUNNING:-0}" == "0" ]]; then
    info "Bağımsız güncelleme kipi çalışıyor... ön gereksinimler denetleniyor."

    if [[ -f "$BUNDLE_DIR/scripts/02a-submodules.sh" ]]; then
        bash "$BUNDLE_DIR/scripts/02a-submodules.sh" || die "Alt modüller hazırlanamadı"
    fi

    sparsify_checkout_paths installer/ assets/ uninstall.sh

    if [[ -f "$BUNDLE_DIR/scripts/02-all-packages.sh" && -d "$BUNDLE_DIR/installer" ]]; then
        info "Çekirdek, kabuk, tema ve araç bağımlılıkları denetleniyor..."
        bash "$BUNDLE_DIR/scripts/02-all-packages.sh" || warn "02-all-packages.sh uyarılar bildirdi"
    else
        warn "Bağımlılık denetimi atlanıyor: scripts/02-all-packages.sh ya da installer/ eksik."
    fi

    info "Takılmasız güncelleme için yet-another-monochrome-icon-set siliniyor..."
    if [ -z "${SHELL_DIR-}" ]; then
        warn "SHELL_DIR ayarlı değil. Sisteme zarar vermemek için silme durduruldu."
        return 1 2>/dev/null || exit 1
    fi
    TARGET_DIR="$SHELL_DIR/assets/icons/yet-another-monochrome-icon-set"
    if [ -d "$TARGET_DIR" ]; then
        if ! rm -rf "$TARGET_DIR"; then
            warn "yet-another-monochrome-icon-set silinemedi."
            return 1 2>/dev/null || exit 1
        fi
    fi

    info "Caelestia hizmetleri kuruluyor..."
    if [[ -f "$BUNDLE_DIR/scripts/06-services.sh" ]]; then
        bash "$BUNDLE_DIR/scripts/06-services.sh" || warn "06-services.sh başarısız oldu"
    fi

    info "Otomatik başlatma ortam değişkenleri güncelleniyor"
    if [[ -f "$BUNDLE_DIR/scripts/10-autostart.sh" ]]; then
        bash "$BUNDLE_DIR/scripts/10-autostart.sh" || warn "10-autostart.sh başarısız oldu"
    fi

    # The default wallpaper pack is a step of its own in a full install, but an
    # update only runs 03-deploy-configs, this script and 09-system-tweaks, so
    # fetch it from here to keep updates supplied with it. The script is
    # idempotent: it exits on its own once the pack is already present.
    info "Varsayılan duvar kâğıdı paketi indiriliyor..."
    if [[ -f "$BUNDLE_DIR/scripts/03a-wallpapers.sh" ]]; then
        bash "$BUNDLE_DIR/scripts/03a-wallpapers.sh" || warn "03a-wallpapers.sh başarısız oldu"
    fi
fi

info "Caelestia kabuğu derleniyor..."

if [ ! -d "$SHELL_DIR" ]; then
    err "Kabuk dizini bulunamadı: $SHELL_DIR!"
    exit 1
fi

if command -v python3 >/dev/null 2>&1 && [[ -f "$BUNDLE_DIR/.github/scripts/check_qml_deployment.py" ]]; then
    python3 "$BUNDLE_DIR/.github/scripts/check_qml_deployment.py" --source-root "$SHELL_DIR" || {
        err "QML kaynak uyumluluk doğrulaması başarısız oldu."
        exit 1
    }
fi

cd "$SHELL_DIR" || exit 1

shell_qt_abi() {
    pkg-config --modversion Qt6Core 2>/dev/null | grep -oE '^[0-9]+\.[0-9]+' || true
}

shell_release_tag() {
    sed -nE 's/^[[:space:]]*VERSION=//p' "$BUNDLE_DIR/.github/version.env" 2>/dev/null | tr -d '[:space:]'
}

# The prebuilt archive holds one released revision, so it may only stand in for a
# tree that is that revision: the released tag itself (an update pinned to a
# version) or main sitting on its remote tip. A branch, a stale main, or a
# checkout carrying commits of its own builds locally instead of letting the
# archive replace them. Main that has moved on since its last release cannot be
# told apart from that release here - version.env still names it - so such a tree
# is replaced by the release the archive was built from.
checkout_may_use_prebuilt() {
    local head revision
    revision="$(shell_release_tag)"
    [[ -n "$revision" ]] || return 1

    head="$(git -C "$BUNDLE_DIR" rev-parse HEAD 2>/dev/null || true)"
    [[ -n "$head" ]] || return 1

    if [[ "$(git -C "$BUNDLE_DIR" describe --tags --exact-match "$head" 2>/dev/null || true)" == "$revision" ]]; then
        return 0
    fi

    [[ "$(git -C "$BUNDLE_DIR" branch --show-current 2>/dev/null || true)" == "main" ]] || return 1
    [[ "$head" == "$(git -C "$BUNDLE_DIR" rev-parse --verify --quiet refs/remotes/origin/main 2>/dev/null || true)" ]]
}

try_download_prebuilt_shell() {
    local arch qt_abi tag tmp_archive url checksum_status asset candidate listing
    arch="$(uname -m)"
    [[ "$arch" == "x86_64" ]] || return 1
    [[ -f /etc/arch-release ]] || return 1
    qt_abi="$(shell_qt_abi)"
    tag="$(shell_release_tag)"
    [[ -n "$qt_abi" && -n "$tag" ]] || return 1

    tmp_archive="$(mktemp --suffix=.tar.gz)"
    url=""
    info "Hazır derlenmiş kabuk dosyaları indiriliyor (${tag}, Qt ${qt_abi})..."
    for asset in "caelestia-kde-${arch}-qt${qt_abi}.tar.gz" "caelestia-shell-${arch}-qt${qt_abi}.tar.gz"; do
        candidate="https://github.com/mmerchin/caelestia-kde/releases/download/${tag}/${asset}"
        if fetch_asset "$candidate" "$tmp_archive" --progress-bar; then
            url="$candidate"
            break
        fi
        rm -f "$tmp_archive"
    done
    if [[ -z "$url" ]]; then
        warn "${tag} (Qt ${qt_abi}) için yayımlanmış hazır kabuk dosyası yok - yerel derlemeye geçiliyor."
        return 1
    fi

    checksum_status=0
    verify_download "$url" "$tmp_archive" || checksum_status=$?
    if [[ "$checksum_status" -eq 1 ]]; then
        warn "$url için sağlama toplamı uyuşmuyor - yerel derlemeye geçiliyor."
        rm -f "$tmp_archive"
        return 1
    elif [[ "$checksum_status" -eq 2 ]]; then
        warn "$url için yayımlanmış sağlama toplamı yok - doğrulamadan açılıyor (SHA-256 $(file_sha256 "$tmp_archive"))."
    else
        ok "Hazır kabuk dosyaları yayımlanan sağlama toplamıyla eşleşiyor."
    fi

    # Nothing above compared the archive against a published hash for the first two
    # cases, and this extraction writes into $HOME/.config and $HOME/.local, so refuse an
    # archive carrying setuid or escaping entries even when there is no hash to check.
    if ! archive_entries_are_safe "$tmp_archive"; then
        warn "$url açılmıyor: arşivde setuid, setgid ya da dışarı taşan girdiler var."
        rm -f "$tmp_archive"
        return 1
    fi

    info "Hazır kabuk dosyaları açılıyor..."
    mkdir -p "$HOME/.local" "$HOME/.config"
    listing="$(mktemp)" || {
        rm -f "$tmp_archive"
        return 1
    }
    if ! tar -tzf "$tmp_archive" > "$listing" \
        || ! grep -q '^bin/' "$listing" \
        || ! grep -q '^lib/caelestia/' "$listing"; then
        warn "Hazır kabuk dosyasında CMake’e ait CLI/veri ağacı yok - yerel derlemeye geçiliyor."
        rm -f "$listing" "$tmp_archive"
        return 1
    fi
    if ! tar -C "$HOME/.local" -xzf "$tmp_archive" lib bin \
        || ! tar -C "$HOME/.config" -xzf "$tmp_archive" quickshell; then
        warn "Hazır kabuk arşivi açılamadı"
        rm -f "$listing" "$tmp_archive"
        return 1
    fi
    rm -f "$tmp_archive"

    prune_deployed_shell "$listing" "quickshell/caelestia"
    rm -f "$listing"
    return 0
}

backup_shell_config() {
    local src="$HOME/.config/quickshell/caelestia"
    local root="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/backups"

    if [[ ! -d "$src" ]]; then
        return 0
    fi

    local dest
    if ! dest="$(snapshot_dir "$src" "$root" "quickshell-caelestia" 3)"; then
        err "Kabuk yapılandırması şuraya yedeklenemedi: $root"
        return 1
    fi

    info "Kabuk yapılandırması yedeklendi: $dest"
    return 0
}

backup_shell_config || exit 1

SHELL_PREBUILT=0
if [[ -z "${CAELESTIA_FORCE_BUILD_SHELL:-}" ]] \
    && checkout_may_use_prebuilt \
    && command -v curl >/dev/null 2>&1; then
    if try_download_prebuilt_shell; then
        SHELL_PREBUILT=1
        ok "Sürümdeki hazır kabuk dosyaları kullanılıyor."
    fi
fi


if [[ "$SHELL_PREBUILT" -eq 1 ]]; then
    info "Yerel kabuk derlemesi atlanıyor; hazır dosyalar kuruldu."
else
    if ! linguist_tools_available; then
        info "Arayüz çevirileri için Qt Linguist araçları kuruluyor..."
        install_linguist_tools "$BASE_DISTRO" || warn "Linguist araçları kurulamadı; kabuk İngilizce kalacak."
    fi

    info "CMake yapılandırılıyor..."
    prepare_build_dir build
    cmake -G "$CMAKE_GENERATOR" -B build -DCMAKE_BUILD_TYPE=Release -DCAELESTIA_CACHE_DEPS=ON -DCAELESTIA_OFFLINE="${CAELESTIA_OFFLINE:-OFF}" -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DINSTALL_BINDIR="bin" -DINSTALL_DATADIR="lib/caelestia" -DINSTALL_QSCONFDIR="$HOME/.config/quickshell/caelestia" -DINSTALL_LIBDIR="lib/caelestia" -DINSTALL_QMLDIR="lib/qt6/qml" || {
        err "CMake yapılandırması başarısız oldu."
        exit 1
    }

    info "$BUILD_JOBS paralel işle derleniyor..."
    BUILD_LOG="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/shell-build.log"
    mkdir -p "$(dirname "$BUILD_LOG")"
    set +e
    caelestia_build cmake --build build -j"$BUILD_JOBS" -- -l "$BUILD_LOAD" 2>&1 | tee "$BUILD_LOG" | grep -vE --line-buffered 'warning:|note:'
    _build_rc=${PIPESTATUS[0]}
    set -e
    if [[ $_build_rc -ne 0 ]]; then
        err "Derleme başarısız oldu. Günlüğün tamamı: $BUILD_LOG"
        show_build_errors "$BUILD_LOG"
        exit 1
    fi

    info "Kullanıcının yerel dizinine kuruluyor..."
    if ! cmake --install build 2>&1 | tee -a "$BUILD_LOG"; then
        err "Kurulum başarısız oldu. Günlüğün tamamı: $BUILD_LOG"
        exit 1
    fi

    prune_deployed_shell build/install_manifest.txt "$(dirname -- "$(install_shell_config)")"
fi

kwin_plugin_version() {
    local ver=""
    if [[ -f /usr/include/kwin/config-kwin.h ]]; then
        ver="$(grep -oE 'KWIN_PLUGIN_VERSION_STRING "[^"]+"' /usr/include/kwin/config-kwin.h 2>/dev/null | cut -d'"' -f2 || true)"
    fi
    if [[ -z "$ver" ]] && command -v kwin_wayland >/dev/null 2>&1; then
        ver="$(kwin_wayland --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true)"
    fi
    printf '%s\n' "${ver:-unknown}"
}

effect_kwin_version() {
    local so="$1"
    grep -aoE 'org\.kde\.kwin\.EffectPluginFactory[0-9]+\.[0-9]+\.[0-9]+' "$so" 2>/dev/null | head -n1 | sed 's/org\.kde\.kwin\.EffectPluginFactory//' || true
}

WS_STAMP="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/workspace-tracker.installed"

ws_built_effect() {
    local built
    shopt -s nullglob globstar
    for built in kwin-effects/workspace-tracker/build/**/*.so; do
        shopt -u nullglob globstar
        printf '%s\n' "$built"
        return 0
    done
    shopt -u nullglob globstar
    return 1
}

ws_signature() {
    local built="$1" installed="$2"
    printf '%s %s %s\n' \
        "$(kwin_plugin_version)" \
        "$(file_sha256 "$built")" \
        "$(stat -c '%s:%Y' "$installed" 2>/dev/null || echo missing)"
}

ws_installed_path() {
    local base="$1" dir
    for dir in /usr/lib/qt6/plugins/kwin/effects/plugins /usr/lib64/qt6/plugins/kwin/effects/plugins; do
        [[ -f "$dir/$base" ]] && { printf '%s\n' "$dir/$base"; return 0; }
    done
    return 1
}

ws_effect_up_to_date() {
    local built installed kwin_ver
    built="$(ws_built_effect)" || return 1
    installed="$(ws_installed_path "$(basename "$built")")" || return 1
    kwin_ver="$(kwin_plugin_version)"
    if [[ -n "$kwin_ver" && "$kwin_ver" != "unknown" ]]; then
        [[ "$(effect_kwin_version "$installed")" == "$kwin_ver" ]] || return 1
        [[ "$(effect_kwin_version "$built")" == "$kwin_ver" ]] || return 1
    fi
    [[ -f "$WS_STAMP" ]] || return 1
    [[ "$(cat "$WS_STAMP")" == "$(ws_signature "$built" "$installed")" ]]
}

ws_record_install() {
    local built installed
    built="$(ws_built_effect)" || return 0
    installed="$(ws_installed_path "$(basename "$built")")" || return 0
    mkdir -p "$(dirname "$WS_STAMP")"
    ws_signature "$built" "$installed" > "$WS_STAMP"
}

# A run that could not put the plugin in place must not leave KWin loading an effect
# that is not on disk: KWin reports nothing, and the shell's guard turns it into a
# warning toast on every login. Switch the effect off and drop the stamp, so the next
# run rebuilds instead of trusting a file that is missing.
ws_leave_effect_off() {
    ws_installed_path kwin_workspace_tracker.so >/dev/null 2>&1 && return 0

    rm -f "$WS_STAMP"
    if command -v kwriteconfig6 >/dev/null 2>&1; then
        kwriteconfig6 --file kwinrc --group Plugins --key kwin_workspace_trackerEnabled false
    fi
    qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
    info "Efekt kurulabilene kadar çalışma alanı izleme kapalı."
}

info "workspace-tracker KWin efekti derlenip kuruluyor..."
ws_target_kwin_ver="$(kwin_plugin_version)"
if ws_prev_built="$(ws_built_effect 2>/dev/null)"; then
    if [[ -n "$ws_target_kwin_ver" && "$ws_target_kwin_ver" != "unknown" ]] \
        && [[ "$(effect_kwin_version "$ws_prev_built")" != "$ws_target_kwin_ver" ]]; then
        info "KWin sürümü değişti ($ws_target_kwin_ver) — workspace-tracker derleme önbelleği temizleniyor..."
        rm -rf kwin-effects/workspace-tracker/build
    fi
fi
prepare_build_dir kwin-effects/workspace-tracker/build
WS_INSTALLED=0
WS_RECONFIGURE=1
if cmake -G "$CMAKE_GENERATOR" -B kwin-effects/workspace-tracker/build -S kwin-effects/workspace-tracker -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/dev/null; then
    WS_BUILD_LOG="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/workspace-tracker-build.log"
    if ! caelestia_build cmake --build kwin-effects/workspace-tracker/build -j"$BUILD_JOBS" -- -l "$BUILD_LOAD" >"$WS_BUILD_LOG" 2>&1; then
        warn "Çalışma alanı izleyici derlenemedi. Günlüğün tamamı: $WS_BUILD_LOG"
        show_build_errors "$WS_BUILD_LOG"
    elif ws_effect_up_to_date; then
        info "Çalışma alanı izleyici zaten güncel; sistem kurulumu atlanıyor."
        WS_INSTALLED=1
        WS_RECONFIGURE=0
    elif ! install_staged_tree / cmake --install "$PWD/kwin-effects/workspace-tracker/build"; then
        warn "Çalışma alanı izleyicinin sistem kurulumu başarısız oldu."
    else
        WS_INSTALLED=1
        ws_record_install
    fi
else
    warn "Çalışma alanı izleyici yapılandırılamadı; KWin efekti derlemesi atlanıyor."
fi

if [[ $WS_INSTALLED -eq 1 ]]; then
    if command -v kwriteconfig6 >/dev/null 2>&1; then
        kwriteconfig6 --file kwinrc --group Plugins --key kwin_workspace_trackerEnabled true
    fi
    if [[ $WS_RECONFIGURE -eq 1 ]]; then
        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect kwin_workspace_tracker 2>/dev/null || true
        qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
        ok "workspace-tracker KDE’ye kuruldu."
    fi
else
    ws_leave_effect_off
fi

QML_BASE="$HOME/.local/lib/qt6/qml"
QML_MODULES=(
    Caelestia
    Caelestia/Components
    Caelestia/Config
    Caelestia/Settings
    Caelestia/Models
    Caelestia/Services
    Caelestia/Services/QuickShare
    Caelestia/Blobs
    Caelestia/Images
    Caelestia/Layouts
    M3Shapes
)

for module in "${QML_MODULES[@]}"; do
    module_dir="$QML_BASE/$module"
    if [[ ! -f "$module_dir/qmldir" ]]; then
        err "QML modül üst verisi eksik: $module_dir/qmldir"
        exit 1
    fi

    shopt -s nullglob
    plugin_files=("$module_dir"/*.so)
    shopt -u nullglob
    if [[ ${#plugin_files[@]} -eq 0 ]]; then
        err "$module_dir içinde QML eklenti kitaplığı eksik"
        exit 1
    fi
done

export QML2_IMPORT_PATH="$QML_BASE${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"

if ! refresh_installed_lock_modules; then
    warn "Giriş ekranının QML eklentileri tazelenemedi; 05-sddm-theme.sh yeniden çalıştırılmalı."
fi

# The two helpers the shell elevates through polkit. They are installed here as root
# rather than read from next to the shell, because a source install keeps the shell in
# the user's home: pkexec handed a path from there would run this user's code as root
# behind a prompt for a feature they did ask for.
info "Yetkili yardımcılar kuruluyor..."
for helper in quickshare_setup.sh ollama_setup.sh; do
    if installed_helper="$(install_privileged_helper "$BUNDLE_DIR/shell/scripts/$helper")"; then
        ok "Yetkili yardımcı kuruldu: $installed_helper"
    else
        warn "$helper root’a ait yardımcı olarak kurulamadı; ilgili özellik elle çalıştırma isteyecek."
    fi
done

write_shell_environment

mkdir -p ~/.local/bin ~/.config/systemd/user

install -m 644 "$BUNDLE_DIR/scripts/lib/update-state.sh" "$(install_lib_dir)/update-state.sh"
info "Güncelleme denetleyicisi birimleri kuruluyor..."
install -m 644 "$BUNDLE_DIR/src/systemd/caelestia-update-checker.service" ~/.config/systemd/user/caelestia-update-checker.service
install -m 644 "$BUNDLE_DIR/src/systemd/caelestia-update-checker.timer" ~/.config/systemd/user/caelestia-update-checker.timer
if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then
    systemctl --user daemon-reload || true
    systemctl --user enable --now caelestia-update-checker.timer || true
    ok "Güncelleme denetleyicisi zamanlayıcısı etkinleştirildi"
else
    info "Güncelleme denetleyicisi zamanlayıcısı kurulumu atlanıyor (XDG_RUNTIME_DIR yok)"
fi

DEST_DIR="$HOME/.config/quickshell/caelestia/assets/icons/yet-another-monochrome-icon-set"
TMP_DIR="${DEST_DIR}.tmp"

mkdir -p "$(dirname "$DEST_DIR")"

rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

if rsync -a --chmod=u+w --exclude='.git' "$BUNDLE_DIR/src/yet-another-monochrome-icon-set/" "$TMP_DIR/"; then
    rm -rf "$DEST_DIR"
    mv "$TMP_DIR" "$DEST_DIR"
    info "Yet another monochrome simge seti başarıyla kopyalandı."
else
    rm -rf "$TMP_DIR"
    warn "yet-another-monochrome-icon-set kopyalanamadı."
fi

record_installed_revision "$BUNDLE_DIR" "$HOME/.config/quickshell/caelestia" || true

# Outside the deploy guard on purpose: CAELESTIA_SKIP_DEPLOY is about the config files this
# step deploys, and this is the assets an older install left behind.
cleanup_legacy_fonts

if [[ "${CAELESTIA_SKIP_DEPLOY:-0}" == "0" && "${APPLY_LOCKSCREEN:-true}" != "false" ]]; then
    cleanup_legacy_lockscreen
    if install_lockscreen_greeter; then
        configure_lockscreen_greeter || true
    fi
elif [[ "${APPLY_LOCKSCREEN:-true}" == "false" ]]; then
    skip "Kilit ekranı karşılayıcısı kullanıcı tercihiyle kapalı."
else
    info "KDE kilit ekranı kurulumu ve yapılandırması atlandı."
fi

ok "Caelestia kabuğu ve KDE köprüleri derlenip kullanıcı dizinine başarıyla kuruldu."
