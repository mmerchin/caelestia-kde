#!/usr/bin/env bash
# The "lock" SDDM theme: the shell's lock screen run as the login screen. Its QML is
# not kept twice; it is assembled from the shell package's lock screen, the small SDDM
# entry point in src/sddm/themes/lock and the shell's own QML plugins.

# Two system modules the lock screen imports cannot be shadowed in the greeter, since
# SDDM puts the system QML directory in front of every other import path; the shims in
# imports/CaelestiaLogin stand in for them under names of their own.
rewrite_lock_imports() {
    find "$1" -name '*.qml' -type f -exec sed -i \
        -e 's|^import org\.kde\.plasma\.private\.sessions$|import CaelestiaLogin.Sessions|' \
        -e 's|^import org\.kde\.kscreenlocker as ScreenLocker$|import CaelestiaLogin.ScreenLocker as ScreenLocker|' \
        {} +
}

# Copies the shell's QML plugins into the theme. The greeter runs as the sddm user and
# must not load code out of a user's home, and the plugins find their libraries through
# $ORIGIN, so the directories are taken whole.
stage_lock_modules() {
    local stage="$1"
    local qml_base="${CAELESTIA_QML_BASE:-$HOME/.local/lib/qt6/qml}"
    local module

    for module in Caelestia M3Shapes; do
        if [[ ! -f "$qml_base/$module/qmldir" ]]; then
            return 1
        fi
    done

    mkdir -p "$stage/imports"
    for module in Caelestia M3Shapes; do
        rm -rf "${stage:?}/imports/$module"
        cp -r --no-dereference -- "$qml_base/$module" "$stage/imports/$module"
    done

    # The shell's translation catalogues; the plugin looks for them in the shell's
    # config directory, which the greeter cannot read.
    local translations="${CAELESTIA_TRANSLATIONS_SRC:-$HOME/.config/quickshell/caelestia/translations}"
    rm -rf "${stage:?}/translations"
    mkdir -p "$stage/translations"
    if compgen -G "$translations/caelestia_*.qm" >/dev/null; then
        cp -- "$translations"/caelestia_*.qm "$stage/translations/"
    fi
}

# assemble_lock_theme BUNDLE_DIR STAGE
assemble_lock_theme() {
    local bundle="$1"
    local stage="$2"
    local contents="$bundle/src/kde/shells/caelestia.desktop/contents"

    cp -r -- "$bundle/src/sddm/themes/lock/." "$stage/"
    cp -r -- "$contents/lockscreen" "$stage/lockscreen"
    cp -r -- "$contents/fonts" "$stage/fonts"
    rewrite_lock_imports "$stage/lockscreen"

    if ! stage_lock_modules "$stage"; then
        warn "Kabuğun QML eklentileri henüz derlenmemiş; giriş ekranı kabuk kurulunca tamamlanacak."
    fi
}

# Refreshes the plugins of an installed lock theme after the shell was rebuilt: the
# theme's QML and the plugins have to come from the same build.
refresh_installed_lock_modules() {
    local install_dir="/usr/share/sddm/themes/caelestia"
    [[ -d "$install_dir/lockscreen" ]] || return 0

    local stage
    stage="$(mktemp -d)"
    if ! stage_lock_modules "$stage"; then
        rm -rf "$stage"
        return 1
    fi

    local module
    for module in imports/Caelestia imports/M3Shapes translations; do
        caelestia_sudo mkdir -p "$install_dir/$module"
        if ! privileged_copy_tree "$stage/$module" "$install_dir/$module"; then
            rm -rf "$stage"
            return 1
        fi
    done
    rm -rf "$stage"
    caelestia_sudo find "$install_dir/imports" "$install_dir/translations" -type d -exec chmod 755 {} +
    caelestia_sudo find "$install_dir/imports" "$install_dir/translations" -type f -exec chmod 644 {} +
}

# The SDDM configuration of the lock theme. The greeter runs under KWin as on Plasma's
# own login manager, with its on-screen keyboard, and KWin is handed the device choice
# the session gets from environment.d, which SDDM does not read.
lock_theme_dropin() {
    local install_dir="/usr/share/sddm/themes/caelestia"
    local user="${SUDO_USER:-$(id -un)}"
    local kwin_env="" line lang=""

    for line in $(cat /etc/environment.d/*.conf 2>/dev/null | grep -E '^KWIN_[A-Z_]+=[^[:space:]]+$'); do
        kwin_env+="$line "
    done
    if [[ -n "$kwin_env" ]]; then
        kwin_env="env $kwin_env"
    fi

    lang="$(sed -n 's/^LANG=//p' /etc/locale.conf 2>/dev/null | tail -n 1)"

    local inputmethod=""
    if [[ -f /usr/share/applications/org.kde.plasma.keyboard.desktop ]]; then
        inputmethod=" --inputmethod plasma-keyboard"
    fi

    cat <<DROPIN
[General]
DisplayServer=wayland
InputMethod=
Numlock=on
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell,QML_XHR_ALLOW_FILE_READ=1,QML_IMPORT_PATH=$install_dir/imports,CAELESTIA_TRANSLATIONS_DIR=$install_dir/translations,CAELESTIA_GREETER_USER=$user${lang:+,LANG=$lang}

[Wayland]
CompositorCommand=${kwin_env}kwin_wayland --drm --no-lockscreen --no-global-shortcuts --no-kactivities${inputmethod} --locale1

[Theme]
Current=caelestia
DROPIN
}
