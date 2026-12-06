#!/usr/bin/env bash
# editor integrations, Spicetify, Discord/Equibop, Todoist and Firefox theming.
# INSTALL_SPICETIFY, INSTALL_DISCORD, INSTALL_TODOIST, INSTALL_FIREFOX_THEME),

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/download.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/packages.sh"

BUNDLE_DIR="${BUNDLE_DIR:?BUNDLE_DIR ayarlı değil}"
SRC_DIR="$BUNDLE_DIR/src"
DOTS_DIR="$SRC_DIR/dots"
EXTRA_DIR="$SRC_DIR/dots-extra"

echo
echo "  İsteğe Bağlı Bileşenler"
echo ""

deploy_file() {
    local src="$1" dst="$2"
    if [[ -f "$src" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp "$src" "$dst"
        echo "    Dağıtıldı: $dst"
    else
        echo "    [WARN] İsteğe bağlı dosya eksik: $src"
    fi
}

if [[ "${INSTALL_VSCODE:-false}" == "true" ]]; then
    echo "  VSCode/VSCodium tümleşimi kuruluyor..."
    install_if_missing code visual-studio-code-bin || true
    install_if_missing codium vscodium-bin || true

    deploy_vscode() {
        local cfgdir="$1" bin="$2"
        if command -v "$bin" >/dev/null 2>&1; then
            deploy_file "$DOTS_DIR/vscode/settings.json" "$HOME/.config/$cfgdir/User/settings.json"
            deploy_file "$DOTS_DIR/vscode/keybindings.json" "$HOME/.config/$cfgdir/User/keybindings.json"
            local vsix="$DOTS_DIR/vscode/caelestia-vscode-integration/caelestia-vscode-integration-1.2.0.vsix"
            if [[ -f "$vsix" ]]; then
                "$bin" --install-extension "$vsix" >/dev/null 2>&1 || true
                echo "    caelestia-vscode-integration kuruldu: $bin"
            else
                echo "    [WARN] caelestia-vscode-integration .vsix bulunamadı"
            fi
        fi
    }
    deploy_vscode "Code" "code"
    deploy_vscode "VSCodium" "codium"
fi

if [[ "${INSTALL_ZED:-false}" == "true" ]]; then
    echo "  Zed kuruluyor..."
    if [[ "$BASE_DISTRO" == "arch" ]]; then
        install_if_missing zed zed-editor || true
    else
        install_if_missing zed || true
    fi
    deploy_file "$DOTS_DIR/zed/keymap.json" "$HOME/.config/zed/keymap.json"
    deploy_file "$DOTS_DIR/zed/settings.json" "$HOME/.config/zed/settings.json"
fi

if [[ "${INSTALL_SPICETIFY:-false}" == "true" ]]; then
    echo "  Spicetify kuruluyor..."
    install_if_missing spicetify-cli || true

    theme_css="$EXTRA_DIR/spicetify/Themes/caelestia/user.css"
    [[ -f "$theme_css" ]] || theme_css="$DOTS_DIR/spicetify/Themes/caelestia/user.css"
    deploy_file "$theme_css" "$HOME/.config/spicetify/Themes/caelestia/user.css"

    if command -v spicetify >/dev/null 2>&1; then
        spicetify apply >/dev/null 2>&1 || warn "spicetify apply başarısız oldu"
    else
        warn "spicetify bulunamadı; tema dağıtıldı ama uygulanmadı"
    fi
fi

if [[ "${INSTALL_DISCORD:-false}" == "true" ]]; then
    echo "  Discord/Equibop kuruluyor..."
    if [[ "$BASE_DISTRO" == "arch" ]]; then
        install_if_missing discord equibop-bin || true
    else
        install_if_missing discord || true
    fi
fi

# Todoist (AppImage)
if [[ "${INSTALL_TODOIST:-false}" == "true" ]]; then
    echo "  Todoist AppImage kuruluyor..."
    appimage="$HOME/.local/bin/todoist.AppImage"
    if [[ -x "$appimage" ]]; then
        skip "Todoist zaten kurulu."
    else
        mkdir -p "$HOME/.local/bin"
        echo "  Todoist AppImage indiriliyor..."
        appimage_url="https://todoist.com/linux_app/appimage"
        if curl -L --fail -o "$appimage" "$appimage_url" 2>/dev/null; then
            appimage_status=0
            verify_download "$appimage_url" "$appimage" || appimage_status=$?
            if [[ "$appimage_status" -eq 1 ]]; then
                rm -f "$appimage"
                warn "Todoist AppImage sağlama toplamı uyuşmuyor - kurulmuyor."
            else
                if [[ "$appimage_status" -eq 2 ]]; then
                    warn "Todoist sağlama toplamı yayımlamıyor; AppImage’ın SHA-256 değeri: $(file_sha256 "$appimage")."
                fi
                chmod +x "$appimage"
                ok "Todoist kuruldu: $appimage"
            fi
        else
            warn "Todoist indirilemedi (ağ sorunu?). Atlanıyor."
        fi
    fi
fi

if [[ "${INSTALL_FIREFOX_THEME:-false}" == "true" ]]; then
    echo "  Firefox teması kuruluyor..."
    install_if_missing firefox || true

    profiles_dir="$HOME/.mozilla/firefox"
    if [[ ! -d "$profiles_dir" ]]; then
        warn "Henüz Firefox profil dizini yok. Firefox’u bir kez açın, sonra yeniden çalıştırın."
    else
        deployed=0
        for profile in "$profiles_dir"/*.default "$profiles_dir"/*.default-release "$profiles_dir"/*.default-esr; do
            [[ -d "$profile" ]] || continue
            deployed=1
            deploy_file "$DOTS_DIR/firefox/user.js" "$profile/user.js"
            deploy_file "$DOTS_DIR/firefox/userChrome.css" "$profile/chrome/userChrome.css"
        done
        if [[ "$deployed" -eq 0 ]]; then
            warn "Firefox profili bulunamadı. Firefox’u bir kez açın, sonra yeniden çalıştırın."
        fi
    fi

fi

ok "İsteğe bağlı bileşenler tamamlandı."
