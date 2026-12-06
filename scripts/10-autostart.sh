#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/install-kind.sh"

BUNDLE_DIR="${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

AUTOSTART_DIR="$HOME/.config/autostart"
mkdir -p "$AUTOSTART_DIR"
mkdir -p "$HOME/.local/bin"

echo
echo ""
info "Otomatik başlatma girdileri kuruluyor"
echo ""

SHELL_CONFIG="$(install_shell_config)"
QML_IMPORT_PATH="$(install_qml_import_path)"
LIB_DIR="$(install_lib_dir)"
BIN_DIR="$(install_bin_dir)"

if command -v quickshell >/dev/null 2>&1; then
    QUICKSHELL_PATH="$(command -v quickshell)"
elif command -v qs >/dev/null 2>&1; then
    QUICKSHELL_PATH="$(command -v qs)"
elif [ -x "/usr/bin/quickshell" ]; then
    QUICKSHELL_PATH="/usr/bin/quickshell"
elif [ -x "/usr/local/bin/quickshell" ]; then
    QUICKSHELL_PATH="/usr/local/bin/quickshell"
else
    die "Quickshell kurulu değil ya da PATH içinde bulunamıyor."
fi

if install_is_packaged; then
    if [[ -f "$HOME/.config/systemd/user/caelestia-shell.service" ]]; then
        rm -f "$HOME/.config/systemd/user/caelestia-shell.service"
        info "Kabuk biriminin kullanıcı kopyası kaldırıldı; kullanılacak olan paketinki."
    fi
    if [[ -f "$HOME/.local/bin/caelestia-autostart.sh" ]]; then
        rm -f "$HOME/.local/bin/caelestia-autostart.sh"
        info "Kabuk başlatıcısının kullanıcı kopyası kaldırıldı; kullanılacak olan paketinki."
    fi
else
    if [[ ! -f "$SHELL_CONFIG" ]]; then
        die "Caelestia kabuğu giriş noktası bulunamadı: $SHELL_CONFIG (önce scripts/08-build-shell.sh çalıştırın)"
    fi

    echo "  Caelestia kabuğu otomatik başlatma girdisi oluşturuluyor..."
    cat > "$HOME/.local/bin/caelestia-autostart.sh" << EOF
#!/bin/bash
# Where this install's files are. environment.d carries the same values for a
# session; they are repeated because the unit can start this outside one.
#
# The command the shell and its widgets call by name must be on PATH for everything
# this spawns: 08-build-shell.sh installs it into ~/.local/bin, which a session started
# by the display manager does not necessarily have on PATH.
export PATH="$BIN_DIR:\$PATH"
export QML2_IMPORT_PATH="$QML_IMPORT_PATH"
export CAELESTIA_LIB_DIR="$LIB_DIR"
export CAELESTIA_BIN_DIR="$BIN_DIR"
export CAELESTIA_SHELL_CONFIG="$SHELL_CONFIG"
export QS_NO_RELOAD_POPUP=1
export QS_DROP_EXPENSIVE_FONTS=1
export QS_DISABLE_CRASH_HANDLER=1
export QSG_RENDER_LOOP=threaded
export QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
# Quickshell imports its Hyprland IPC module even on KDE for API compatibility.
# Its missing-socket warning is expected when this KDE port has no Hyprland instance.
if [[ -z "\${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    if [[ -n "\${QT_LOGGING_RULES:-}" ]]; then
        export QT_LOGGING_RULES="\${QT_LOGGING_RULES};quickshell.hyprland.ipc.warning=false"
    else
        export QT_LOGGING_RULES="quickshell.hyprland.ipc.warning=false"
    fi
fi
# Self-heal Caelestia lock screen if KDE updates or kconf_update reset it
if [ -f "\$HOME/.local/share/plasma/shells/caelestia.desktop/contents/lockscreen/LockScreen.qml" ] || [ -f "/usr/share/plasma/shells/caelestia.desktop/contents/lockscreen/LockScreen.qml" ]; then
    if command -v kreadconfig6 >/dev/null 2>&1 && command -v kwriteconfig6 >/dev/null 2>&1; then
        current_shell="\$(kreadconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" 2>/dev/null || true)"
        if [ "\$current_shell" != "caelestia.desktop" ]; then
            kwriteconfig6 --file plasmashellrc --group "Shell" --key "ShellPackage" "caelestia.desktop" 2>/dev/null || true
        fi
        kwriteconfig6 --file kscreenlockerrc --group "Greeter" --key "Theme" --delete 2>/dev/null || true
    fi
fi
# No --daemonize: the unit supervises this process and sends its stdout/stderr to
# the journal. Detaching would replace that with /dev/null, and every app launched
# from the shell inherits those descriptors - which is how the shell was handing
# apps a stdout that goes nowhere. Vesktop deadlocks in exactly that state when a
# call starts (issue #402); reproducible outside the shell with
# \`vesktop >/dev/null 2>&1\`.
#
# It also makes the old stdbuf wrapper unnecessary: journald stdio is what the
# line-buffering hack worked around, and stdbuf leaked LD_PRELOAD=libstdbuf.so into
# every launched app besides.
exec "$QUICKSHELL_PATH" -n -p "$SHELL_CONFIG"
EOF
    chmod +x "$HOME/.local/bin/caelestia-autostart.sh"

    echo "  Caelestia kabuğu birimi oluşturuluyor..."
    mkdir -p "$HOME/.config/systemd/user"
    cat > "$HOME/.config/systemd/user/caelestia-shell.service" << EOF
[Unit]
Description=Caelestia Shell
PartOf=graphical-session.target
After=graphical-session.target
Before=xdg-desktop-autostart.target

[Service]
Type=exec
Environment=DISABLE_MANGOHUD=1
Environment=LC_COLLATE=C
# Qt Multimedia's FFmpeg backend probes every hardware decoder (CUDA, VDPAU, OpenCL) and
# keeps a discrete NVIDIA card awake for the whole session. VA-API covers the iGPU.
Environment=QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi
Environment=QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=vaapi
ExecStart=%h/.local/bin/caelestia-autostart.sh
# A shell that cannot start is retried, but not in a tight loop: systemd gives up on
# a unit that starts five times in ten seconds, and clearing that state falls to an
# install. Upstream's unit waits the same five seconds between attempts.
Restart=on-failure
RestartSec=5s
TimeoutStopSec=5s
Slice=session.slice
Nice=-5

[Install]
WantedBy=graphical-session.target
EOF
fi

if [[ -f "$AUTOSTART_DIR/caelestiashell.desktop" ]]; then
    rm -f "$AUTOSTART_DIR/caelestiashell.desktop"
    systemctl --user disable app-caelestiashell@autostart.service >/dev/null 2>&1 || true
    info "Kullanımdan kalkmış otomatik başlatma girdisi kaldırıldı; yerini kabuğun birimi aldı."
fi

systemctl --user reset-failed caelestia-shell.service >/dev/null 2>&1 || true

for link in "$HOME"/.config/systemd/user/*.wants/caelestia-shell.service; do
    [[ -L "$link" ]] || continue
    [[ -e "$link" ]] && continue
    rm -f "$link"
    info "Artık var olmayan bir kabuk birimi kopyasını gösteren etkinleştirme bağı kaldırıldı."
done

systemctl --user daemon-reload
if systemctl --user enable caelestia-shell.service >/dev/null 2>&1; then
    ok "Caelestia kabuğu birimi etkinleştirildi."
else
    warn "caelestia-shell.service etkinleştirilemedi; kabuğu 'systemctl --user start caelestia-shell.service' ile başlatın."
fi

echo "  quickshell için KDE Wayland arayüz bildirimi oluşturuluyor..."
mkdir -p "$HOME/.local/share/applications"
QUICKSHELL_CANONICAL_PATH="$(realpath "$QUICKSHELL_PATH")"
cat > "$HOME/.local/share/applications/quickshell.desktop" << DESKEOF
[Desktop Entry]
Type=Application
Name=Quickshell
NoDisplay=true
Exec=$QUICKSHELL_CANONICAL_PATH
X-KDE-Wayland-Interfaces=zkde_screencast_unstable_v1,org_kde_plasma_window_management
DESKEOF
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
elif command -v kbuildsycoca5 >/dev/null 2>&1; then
    kbuildsycoca5 --noincremental >/dev/null 2>&1 || true
fi
ok "Quickshell Wayland arayüz bildirimi oluşturuldu."

echo "  KDE Material You Colors hizmeti kaldırılıyor..."
rm -f "$AUTOSTART_DIR/kde-material-you-colors.desktop" 2>/dev/null || true

KMY_UNIT="$HOME/.config/systemd/user/kde-material-you-colors.service"
if [[ -e "$KMY_UNIT" ]]; then
    systemctl --user disable --now kde-material-you-colors.service >/dev/null 2>&1 || true
    rm -f "$KMY_UNIT"
    systemctl --user daemon-reload
    ok "kde-material-you-colors artık şemayı uygulamıyor; hizmeti kaldırıldı."
else
    skip "kde-material-you-colors hizmeti kurulu değil."
fi

rm -f "$HOME/.local/share/color-schemes/MaterialYou"*.colors 2>/dev/null || true

if [[ -f "$HOME/.config/caelestia/status_icons_order.txt" ]]; then
    skip "Durum simgesi sıra dosyası kabuğa bırakıldı; kabuk onu bar.statusIcons içine taşır."
fi

if [[ -f "$BUNDLE_DIR/assets/org.quickshell.desktop" ]]; then
    echo "  Pencere önizlemeleri için KWin ekran yayını arayüzü isteniyor..."
    mkdir -p "$HOME/.local/share/applications"
    mkdir -p "$HOME/.local/share/icons/hicolor/scalable/apps"
    cp -f "$BUNDLE_DIR/assets/caelestia.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/caelestia.svg" 2>/dev/null || true
    cp -f "$BUNDLE_DIR/assets/caelestia.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/org.quickshell.svg" 2>/dev/null || true
    sed "s|^Exec=.*|Exec=$QUICKSHELL_CANONICAL_PATH|" \
        "$BUNDLE_DIR/assets/org.quickshell.desktop" \
        > "$HOME/.local/share/applications/org.quickshell.desktop" 2>/dev/null || true
    kbuildsycoca6 >/dev/null 2>&1 || true
    echo "  [OK]  Pencere önizleme arayüzü istendi."
fi

ok "Otomatik başlatma girdileri yapılandırıldı."
