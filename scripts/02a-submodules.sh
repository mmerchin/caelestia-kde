#!/usr/bin/env bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/log.sh"
source "$(dirname "${BASH_SOURCE[0]}")/lib/submodules.sh"

BUNDLE_DIR="${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

if [[ -f "$BUNDLE_DIR/.gitmodules" ]]; then
    info "Alt modüller hazırlanıyor..."
    prune_removed_submodules "$BUNDLE_DIR"
    git -C "$BUNDLE_DIR" submodule sync --recursive >/dev/null 2>&1 || true
    git -C "$BUNDLE_DIR" submodule update --init --recursive --depth 1 --jobs "$(nproc 2>/dev/null || echo 1)" >/dev/null 2>&1 || true
fi

if ! submodule_has_content "$BUNDLE_DIR/src/dots"; then
    info "src/dots boş; başka bir yolla getiriliyor."
    if ! ensure_submodule_content "$BUNDLE_DIR" "src/dots"; then
        err "src/dots hâlâ boş ve kurulum onsuz dağıtım yapamaz."
        cat >&2 <<EOF

          Elle getirin:

            git -C "$BUNDLE_DIR" submodule update --init --recursive src/dots

          Bu adımı tek başına çalıştırmak yeniden dener:

            bash "$BUNDLE_DIR/scripts/02a-submodules.sh"

          Yazılamayan bir çalışma kopyası alt modül getiremez. Bu kopya salt
          okunur paylaşılan klasörse, depoyu önce yazılabilir bir dizine
          klonlayın ve kurulumu oradan yapın.
EOF
        exit 1
    fi
fi

ok "src/dots hazır."

if ! submodule_has_content "$BUNDLE_DIR/src/yet-another-monochrome-icon-set"; then
    info "src/yet-another-monochrome-icon-set boş; başka bir yolla getiriliyor."
    if ensure_submodule_content "$BUNDLE_DIR" "src/yet-another-monochrome-icon-set"; then
        ok "Simge seti hazır."
    else
        warn "Simge seti getirilemedi; tek renkli simge teması eksik olacak."
    fi
fi
