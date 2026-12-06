#!/bin/sh

set -eu

{
if [ ! -t 0 ]; then
    REAL_TTY=""
    if [ -t 1 ]; then
        REAL_TTY=$(tty 0>&1 2>/dev/null || true)
    elif [ -t 2 ]; then
        REAL_TTY=$(tty 0>&2 2>/dev/null || true)
    fi

    if [ -z "$REAL_TTY" ] || [ "$REAL_TTY" = "not a tty" ]; then
        _CTTY=$(ps -p $$ -o tty= 2>/dev/null | awk '{print $1}' || true)
        if [ -n "$_CTTY" ] && [ "$_CTTY" != "?" ]; then
            case "$_CTTY" in
                /*) REAL_TTY="$_CTTY" ;;
                *)  REAL_TTY="/dev/$_CTTY" ;;
            esac
        fi
    fi

    if [ -n "$REAL_TTY" ] && [ "$REAL_TTY" != "not a tty" ] && [ -c "$REAL_TTY" ]; then
        exec 0<>"$REAL_TTY" 1<>"$REAL_TTY" 2<>"$REAL_TTY"
    elif [ -c /dev/tty ]; then
        exec 0<>/dev/tty
    else
        echo "  [ERR]   stdin bir terminal değil ve kullanılabilir bir TTY yok." >&2
        echo "  [INFO]  Lütfen kurulum programını doğrudan çalıştırın: bash install.sh" >&2
        exit 1
    fi
fi

REPO="${CAELESTIA_REPO:-https://github.com/mmerchin/caelestia-kde.git}"
BRANCH="${CAELESTIA_BRANCH:-main}"
if [ -z "${CAELESTIA_DIR:-}" ]; then
    if [ -d "$HOME/caelestia/.git" ] || [ ! -d "$HOME/caelestia-kde/.git" ]; then
        DEST="$HOME/caelestia"
    else
        DEST="$HOME/caelestia-kde"
    fi
else
    DEST="$CAELESTIA_DIR"
fi

if ! command -v git >/dev/null 2>&1; then
    echo "  [ERR]   git gerekli ancak kurulu değil." >&2
    exit 1
fi

# Run the setup from this checkout, never whatever scripts/setup.sh
# happens to sit in the current directory.
unset CDPATH
SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
if [ -f "$SCRIPT_DIR/scripts/setup.sh" ]; then
    if [ ! -t 0 ] && [ -c /dev/tty ]; then
        exec bash "$SCRIPT_DIR/scripts/setup.sh" "$@" </dev/tty
    fi
    exec bash "$SCRIPT_DIR/scripts/setup.sh" "$@"
fi

if [ -d "$DEST/.git" ]; then
    echo "  [INFO]  $DEST konumundaki mevcut kopya güncelleniyor"
    git -C "$DEST" pull --ff-only --recurse-submodules
elif [ -e "$DEST" ]; then
    echo "  [ERR]   $DEST zaten var ve bir git kopyası değil; işlem durduruldu." >&2
    exit 1
else
    echo "  [INFO]  $REPO ($BRANCH) deposu $DEST konumuna klonlanıyor"
    git clone -b "$BRANCH" --single-branch --depth 1 --recurse-submodules "$REPO" "$DEST"
fi

if [ ! -t 0 ] && [ -c /dev/tty ]; then
    exec bash "$DEST/scripts/setup.sh" "$@" </dev/tty
fi
exec bash "$DEST/scripts/setup.sh" "$@"
}
