#!/usr/bin/env bash
# ci:allow-no-strict-mode - every failure below is checked explicitly and exits

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"

if [[ -n "${CAELESTIA_WALLPAPERS_DIR:-}" ]]; then
    WALLS_DIR="$CAELESTIA_WALLPAPERS_DIR"
elif [[ -n "${XDG_PICTURES_DIR:-}" ]]; then
    WALLS_DIR="$XDG_PICTURES_DIR/Wallpapers"
elif command -v xdg-user-dir >/dev/null 2>&1 \
        && PICTURES_DIR="$(xdg-user-dir PICTURES 2>/dev/null)" \
        && [[ -n "$PICTURES_DIR" ]]; then
    WALLS_DIR="$PICTURES_DIR/Wallpapers"
else
    WALLS_DIR="$HOME/Pictures/Wallpapers"
fi
PACK_DIR="$WALLS_DIR/dharmx-digital"
DEFAULT_IMAGE="$PACK_DIR/4lge2mhk38aa1.webp"
# Only the wallpapers without people or animals are fetched; the list is reviewed by hand.
ALLOW_LIST="$(dirname "${BASH_SOURCE[0]}")/../src/wallpapers/figursuz.txt"

info "Duvar kâğıdı paketi indiriliyor (dharmx/walls digital)..."

mapfile -t allowed < <(grep -vE '^\s*(#|$)' "$ALLOW_LIST" 2>/dev/null)
if [[ ${#allowed[@]} -eq 0 ]]; then
    warn "Duvar kâğıdı izin listesi eksik ya da boş ($ALLOW_LIST) - paket indirmesi atlanıyor."
    exit 0
fi

if [[ -d "$PACK_DIR" ]] && [[ -n "$(ls -A "$PACK_DIR" 2>/dev/null)" ]]; then
    ok "Duvar kâğıdı paketi zaten mevcut: $PACK_DIR"
    exit 0
fi

if ! command -v git >/dev/null 2>&1; then
    warn "git bulunamadı - duvar kâğıdı paketi indirmesi atlanıyor."
    exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if ! git clone --depth 1 --filter=blob:none --sparse \
        "https://github.com/dharmx/walls.git" "$TMP_DIR/walls" >/dev/null 2>&1; then
    warn "Duvar kâğıdı deposu klonlanamadı - paket indirmesi atlanıyor."
    exit 0
fi

if ! git -C "$TMP_DIR/walls" sparse-checkout set --no-cone "${allowed[@]/#/\/digital\/}" >/dev/null 2>&1; then
    warn "Dijital duvar kâğıtları alınamadı - paket indirmesi atlanıyor."
    exit 0
fi

mkdir -p "$WALLS_DIR"
STAGING="$WALLS_DIR/.dharmx-digital.tmp"
rm -rf "$STAGING"
mkdir -p "$STAGING"

files=()
for name in "${allowed[@]}"; do
    [[ -f "$TMP_DIR/walls/digital/$name" ]] && files+=( "$TMP_DIR/walls/digital/$name" )
done

if [[ ${#files[@]} -eq 0 ]]; then
    rm -rf "$STAGING"
    warn "Duvar kâğıdı paketi boş geldi - atlanıyor."
    exit 0
fi

cp "${files[@]}" "$STAGING/" || {
    rm -rf "$STAGING"
    warn "Duvar kâğıtları kitaplığa kopyalanamadı - atlanıyor."
    exit 0
}

rm -rf "$PACK_DIR"
mv "$STAGING" "$PACK_DIR"

ok "${#files[@]} duvar kâğıdı indirildi: $PACK_DIR"

if [[ -f "$DEFAULT_IMAGE" ]]; then
    info "Varsayılan duvar kâğıdı hazır: $DEFAULT_IMAGE"
else
    warn "Beklenen varsayılan duvar kâğıdı pakette yok: $DEFAULT_IMAGE"
fi

exit 0
