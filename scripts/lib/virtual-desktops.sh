#!/usr/bin/env bash
if [[ -z "${CAELESTIA_VIRTUAL_DESKTOPS_SOURCED:-}" ]]; then
CAELESTIA_VIRTUAL_DESKTOPS_SOURCED=1

ensure_five_virtual_desktops() {
    if [[ "${CAELESTIA_FRESH_INSTALL:-0}" != "1" ]]; then
        skip "Bu bir kurulum değil - sanal masaüstlerine dokunulmuyor."
        return 0
    fi

    local number
    number="$(kreadconfig6 --file kwinrc --group "Desktops" --key "Number" 2>/dev/null || true)"

    if [[ -n "$number" && "$number" != "1" ]]; then
        skip "Mevcut $number sanal masaüstü korunuyor."
        return 0
    fi

    info "5 sanal masaüstü yapılandırılıyor..."
    kwriteconfig6 --file kwinrc --group "Desktops" --key "Number" "5"
    kwriteconfig6 --file kwinrc --group "Desktops" --key "Rows" "1"
    for i in $(seq 1 5); do
        kwriteconfig6 --file kwinrc --group "Desktops" --key "Name_$i" "Desktop $i"
    done
    ok "5 sanal masaüstü yapılandırıldı."
}

fi
