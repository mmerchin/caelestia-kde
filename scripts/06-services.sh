#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/install-kind.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/install-fs.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/virtual-desktops.sh"

echo
echo ""
info "Hizmetler ve KWin yapılandırılıyor"
echo ""

if systemctl --user is-enabled --quiet qs-kwin-bridge.service 2>/dev/null || \
   systemctl --user is-active --quiet qs-kwin-bridge.service 2>/dev/null; then
    echo "  Eski qs-kwin-bridge hizmeti kapatılıyor..."
    systemctl --user disable --now qs-kwin-bridge.service 2>/dev/null || true
fi

echo "  QML çakışmalarını önlemek için eski KWin çalışma alanı kısayolları temizleniyor..."
for i in $(seq 1 10); do
    kwriteconfig6 --file kglobalshortcutsrc --group "kwin" --key "Switch to Desktop $i" "none,none,Switch to Desktop $i"
    kwriteconfig6 --file kglobalshortcutsrc --group "kwin" --key "Window to Desktop $i" "none,none,Move Window to Desktop $i"
done

echo "  Eski quickshell-kde-bridge KWin betiği kapatılıyor..."
kwriteconfig6 --file kwinrc --group "Plugins" --key "quickshell-kde-bridgeEnabled" "false"

ensure_five_virtual_desktops

UINPUT_RULE="/etc/udev/rules.d/70-uinput.rules"
LEGACY_UINPUT_RULE="/etc/udev/rules.d/80-uinput.rules"
UINPUT_RULE_LINE='KERNEL=="uinput", MODE="0600", OPTIONS+="static_node=uinput", TAG+="uaccess"'

uinput_rule_current() {
    [[ -f "$UINPUT_RULE" ]] && grep -q 'TAG+="uaccess"' "$UINPUT_RULE"
}

system_setup_needed() {
    install_is_packaged && return 1
    systemctl is-enabled --quiet keyd.service 2>/dev/null && return 0
    systemctl is-active --quiet keyd.service 2>/dev/null && return 0
    uinput_rule_current || return 0
    [[ ! -f "$LEGACY_UINPUT_RULE" ]] || return 0
    return 1
}

if ! system_setup_needed; then
    if install_is_packaged; then
        skip "Sistem düzeyi yapılandırma pakete ait."
    else
        skip "Sistem düzeyi yapılandırma zaten yerinde."
    fi
else
echo "  Sistem düzeyi yapılandırmalar uygulanıyor (root gerektirir)..."
caelestia_sudo bash -s -- "$USER" "$UINPUT_RULE" "$LEGACY_UINPUT_RULE" "$UINPUT_RULE_LINE" << 'EOF'
TARGET_USER="$1"
UINPUT_RULE="$2"
LEGACY_UINPUT_RULE="$3"
UINPUT_RULE_LINE="$4"
RULE_CHANGED=""

if systemctl is-enabled --quiet keyd.service 2>/dev/null || \
   systemctl is-active --quiet keyd.service 2>/dev/null; then
    echo "  Eski keyd hizmeti kapatılıyor..."
    systemctl disable --now keyd.service 2>/dev/null || true
fi

echo "  ydotoold kuruluyor (ekran klavyesi tuş gönderme hizmeti)..."

if [ -f "$LEGACY_UINPUT_RULE" ]; then
    rm -f "$LEGACY_UINPUT_RULE"
    RULE_CHANGED=1
    if id -nG "$TARGET_USER" | grep -qw input; then
        if gpasswd -d "$TARGET_USER" input >/dev/null 2>&1; then
            echo "  $TARGET_USER 'input' grubundan çıkarıldı (bir sonraki oturum açışta geçerli olur)."
        else
            echo "  $TARGET_USER 'input' grubundan çıkarılamadı; şunu çalıştırın: sudo gpasswd -d $TARGET_USER input"
        fi
    fi
fi

if [ ! -f "$UINPUT_RULE" ]; then
    printf '%s\n' "$UINPUT_RULE_LINE" > "$UINPUT_RULE"
    RULE_CHANGED=1
    echo "  uinput için udev kuralı oluşturuldu (yalnızca etkin oturum, grup üyeliği yok)."
fi

if [ -n "$RULE_CHANGED" ]; then
    udevadm control --reload-rules 2>/dev/null || true
    udevadm trigger --sysname-match=uinput 2>/dev/null || true
fi

if [ ! -e /dev/uinput ]; then
    echo "  /dev/uinput henüz yok; ekran klavyesi buna ihtiyaç duyar. Şununla yükleyin: modprobe uinput"
fi
EOF
fi

mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/ydotoold-wrapper" << 'WRAPPER'
#!/bin/bash
# ydotoold-wrapper  starts ydotoold with uinput access (the active session gets it from the udev rule)
SOCKET="${YDOTOOL_SOCKET:-/run/user/$(id -u)/.ydotool_socket}"
if [ -S "$SOCKET" ] && pidof ydotoold > /dev/null 2>&1; then
    exit 0
fi
exec /usr/bin/ydotoold \
    --socket-path="$SOCKET" \
    --socket-perm=0660
WRAPPER
chmod +x "$HOME/.local/bin/ydotoold-wrapper"
ok "ydotoold-wrapper ~/.local/bin konumuna dağıtıldı."

mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/ydotoold.service" << 'UNIT'
[Unit]
Description=ydotoold tuş gönderme hizmeti
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=%h/.local/bin/ydotoold-wrapper
Restart=on-failure
Environment=YDOTOOL_SOCKET=/run/user/%U/.ydotool_socket

[Install]
WantedBy=graphical-session.target
UNIT
systemctl --user daemon-reload
systemctl --user enable ydotoold.service 2>/dev/null || true
if systemctl --user start ydotoold.service 2>/dev/null; then
    ok "ydotoold başlatıldı."
else
    info "ydotoold bir sonraki oturum açışta başlayacak."
fi
ok "ydotoold hizmeti yapılandırıldı."

configure_quick_share() {
    local bundle="${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
    local setup="$bundle/shell/scripts/quickshare_setup.sh"
    local port_file="$bundle/shell/scripts/quickshare-port"
    local port status

    if install_is_packaged; then
        skip "Paketli kurulumda Quick Share kurulumunu kabuğun kendi istemi yapar."
        return 0
    fi

    if [[ ! -f "$setup" ]]; then
        warn "Quick Share kurulum yardımcısı $setup konumunda yok; dosya alamayabilir."
        return 0
    fi

    if [[ ! -f "$port_file" ]]; then
        warn "Quick Share aktarım bağlantı noktası $port_file içinde yok; dosya alamayabilir."
        return 0
    fi

    # The port the service listens on, read from the file the plugin build bakes it in
    # from: the rule below has to open the port the listener actually binds, and a second
    # copy of the number here is what would let the two drift apart.
    port="$(<"$port_file")"
    if ! [[ "$port" =~ ^[0-9]+$ ]]; then
        warn "$port_file içindeki Quick Share aktarım bağlantı noktası geçerli bir numara değil; dosya alamayabilir."
        return 0
    fi

    status="$(bash "$setup" --status --port "$port" 2>/dev/null || true)"
    if [[ "$status" != *"SETUP=needed"* ]]; then
        skip "Quick Share gereken erişime zaten sahip."
        return 0
    fi

    # The run is elevated, so it happens against the root-owned copy rather than the one
    # in this checkout: sudo given a script this user can rewrite would run the rewrite.
    local privileged=""
    if ! privileged="$(install_privileged_helper "$setup")"; then
        warn "Quick Share kurulumu tamamlanmadı; Ayarlar -> Hizmetler -> Quick Share üzerinden yeniden deneyin."
        return 0
    fi

    if caelestia_sudo bash "$privileged" --port "$port"; then
        ok "Quick Share dosya alabilir: Avahi çalışıyor ve $port bağlantı noktası açık."
    else
        warn "Quick Share kurulumu tamamlanmadı; Ayarlar -> Hizmetler -> Quick Share üzerinden yeniden deneyin."
    fi
}

configure_quick_share

ok "Hizmetler yapılandırıldı."
