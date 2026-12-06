#!/usr/bin/env bash

set -euo pipefail
# Character ranges like [a-z] skip letters such as "i" under tr_TR collation; keep them ASCII.
export LC_COLLATE=C
export CAELESTIA_SETUP_RUNNING=1

tput civis 2>/dev/null || true

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS_DIR="$BUNDLE_DIR/scripts"
export BUNDLE_DIR
export INSTALL_START_EPOCH="$(date +%s)"

export PATH="$HOME/.local/bin:$PATH"

# shellcheck source=scripts/lib/runtime-dir.sh
source "$SCRIPTS_DIR/lib/runtime-dir.sh"

caelestia_runtime_dir || {
    echo "Kurulum kilidi için çalışma zamanı dizini güvenli hâle getirilemedi." >&2
    exit 1
}
exec 9>"$CAELESTIA_RUNTIME_DIR/setup.lock"
flock -n 9 || { echo "Başka bir Caelestia kurulumu zaten çalışıyor."; exit 1; }

# shellcheck source=scripts/lib/privileges.sh
source "$SCRIPTS_DIR/lib/privileges.sh"
# shellcheck source=scripts/lib/packages.sh
source "$SCRIPTS_DIR/lib/packages.sh"
# shellcheck source=scripts/lib/download.sh
source "$SCRIPTS_DIR/lib/download.sh"

run_arch_pacman_install() {
    local -a pkgs=("$@")
    local -a pacman_args=(-S --needed --noconfirm)

    if (( ${#pkgs[@]} == 0 )); then
        return 0
    fi

    caelestia_sudo pacman -Sy --noconfirm >/dev/null 2>&1 || echo "[WARN]  Kurulumdan önce pacman kaynakları yenilenemedi. Devam ediliyor..."
    caelestia_sudo pacman "${pacman_args[@]}" "${pkgs[@]}" && return 0

    echo "[WARN]  pacman kurulumu başarısız oldu. Kaynaklar yenilenip bir kez daha deneniyor..."
    caelestia_sudo pacman -Sy --noconfirm >/dev/null 2>&1 || true
    caelestia_sudo pacman "${pacman_args[@]}" "${pkgs[@]}"
}

normalize_line_endings_first() {
    local -a crlf_files=()
    local convert_choice=""

    mapfile -t crlf_files < <(
        find "$BUNDLE_DIR" -path "$BUNDLE_DIR/.git" -prune -o -type f -name '*.sh' -print0 | \
            xargs -0 grep -Il $'\r' 2>/dev/null || true
    )

    if (( ${#crlf_files[@]} == 0 )); then
        return 0
    fi

    echo "[WARN]  CRLF satır sonlu ${#crlf_files[@]} dosya bulundu."
    while true; do
        read -r -p "Bu depodaki tüm dosyalar dos2unix ile LF biçimine dönüştürülsün mü? [E/h]: " convert_choice
        convert_choice="${convert_choice:-y}"

        case "${convert_choice,,}" in
            y|yes|e|evet)
                if ! command -v dos2unix >/dev/null 2>&1; then
                    echo "[WARN]  dos2unix kurulu değil. Şimdi kurulmaya çalışılıyor..."
                    case "$BASE_DISTRO" in
                        arch)
                            run_arch_pacman_install dos2unix || return 1
                            ;;
                        fedora)
                            caelestia_sudo dnf install -y dos2unix || return 1
                            ;;
                        debian)
                            caelestia_sudo apt-get update && caelestia_sudo apt-get install -y dos2unix || return 1
                            ;;
                        *)
                            echo "[WARN]  Otomatik dos2unix kurulumu için dağıtım algılanamadı."
                            return 1
                            ;;
                    esac
                    echo "[OK]    dos2unix kuruldu."
                fi

                (
                    cd "$BUNDLE_DIR" || exit 1
                    printf '%s\0' "${crlf_files[@]}" | xargs -0 -r dos2unix --
                ) || return 1

                echo "[OK]    Satır sonları LF olarak düzeltildi."
                return 0
                ;;
            n|no|h|hayir|hayır)
                echo "[WARN]  Kullanıcı tercihiyle satır sonu düzeltmesi atlanıyor."
                return 0
                ;;
            *)
                echo "Lütfen e ya da h ile yanıtlayın."
                ;;
        esac
    done
}

if ! normalize_line_endings_first; then
    echo "[FATAL] Satır sonu düzeltme adımı başarısız oldu. Kurulum durduruluyor." >&2
    exit 1
fi

BIN="$BUNDLE_DIR/caelestia-install"

tui_version() {
    tr -d '[:space:]' < "$BUNDLE_DIR/installer/data/tui.version" 2>/dev/null || true
}

release_tag() {
    sed -nE 's/^[[:space:]]*VERSION=//p' "$BUNDLE_DIR/.github/version.env" 2>/dev/null | tr -d '[:space:]'
}

try_download_prebuilt_installer() {
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64|aarch64) ;;
        *) return 1 ;;
    esac

    local version tag tmp_bin url status=0
    version="$(tui_version)"
    tag="$(release_tag)"
    [[ -n "$version" && -n "$tag" ]] || return 1
    tmp_bin="$(mktemp)"
    url="https://github.com/mmerchin/caelestia-kde/releases/download/${tag}/caelestia-install-${arch}-v${version}"
    if ! fetch_asset "$url" "$tmp_bin" --max-time 30 2>/dev/null; then
        rm -f "$tmp_bin"
        return 1
    fi

    verify_download "$url" "$tmp_bin" || status=$?
    if [[ "$status" -eq 1 ]]; then
        echo "[WARN]  Hazır kurulum programının sağlama toplamı uyuşmuyor - yerelde derleniyor." >&2
    elif [[ "$status" -eq 2 ]]; then
        echo "[WARN]  Hazır kurulum programı için yayımlanmış sağlama toplamı yok - yerelde derleniyor." >&2
    fi
    if [[ "$status" -ne 0 ]]; then
        rm -f "$tmp_bin"
        return 1
    fi

    chmod +x "$tmp_bin"
    printf '%s\n' "$tmp_bin"
    return 0
}

start_spinner() {
    echo -n "Caelestia kurulum programı hazırlanıyor"
    {
        while true; do
            printf "."
            sleep 0.5
            printf "."
            sleep 0.5
            printf "."
            sleep 0.5
            printf "\b\b\b   \b\b\b"
        done
    } &
    SPINNER_PID=$!
}

stop_spinner() {
    kill "$SPINNER_PID" 2>/dev/null || true
    wait "$SPINNER_PID" 2>/dev/null || true
    echo ""
}

start_spinner
# The full cleanup trap lands later; until then a Ctrl-C must still stop
# the spinner and hand the terminal back.
trap 'stty sane 2>/dev/null || true; tput cnorm 2>/dev/null || true; kill "${SPINNER_PID:-}" 2>/dev/null || true' EXIT

PREBUILT_BIN=""
if [[ -z "${CAELESTIA_FORCE_BUILD_INSTALLER:-}" ]] && command -v curl >/dev/null 2>&1; then
    PREBUILT_BIN="$(try_download_prebuilt_installer || true)"
fi

if [[ -n "$PREBUILT_BIN" && ! -x "$PREBUILT_BIN" ]]; then
    echo "[WARN]  Hazır kurulum programı indirmesi çalıştırılabilir dosya üretmedi; yerelde derleniyor." >&2
    PREBUILT_BIN=""
fi

if [[ -n "$PREBUILT_BIN" ]]; then
    stop_spinner
    rm -f "$BIN"
    mv "$PREBUILT_BIN" "$BIN"
    echo "[OK]    Hazır kurulum programı kullanılıyor: v$(tui_version)."
else
    stop_spinner
    if [[ -n "${CAELESTIA_FORCE_BUILD_INSTALLER:-}" ]]; then
        echo "[INFO]  CAELESTIA_FORCE_BUILD_INSTALLER ayarlı - yerelde derleniyor."
    else
        echo "[INFO]  v$(tui_version) için hazır derlenmiş dosya yok - yerelde derleniyor."
    fi
    STAMP="$BUNDLE_DIR/installer/build/.tui_stamp"
    if [[ -x "$BIN" && -f "$STAMP" ]] && [[ "$(cat "$STAMP" 2>/dev/null)" == "$(tui_version)" ]]; then
        stop_spinner
        echo "[OK]    Önceden derlenmiş kurulum programı yeniden kullanılıyor (TUI sürümüyle eşleşiyor)."
    else
        MISSING_PKGS=()
        if ! command -v g++ >/dev/null 2>&1; then MISSING_PKGS+=("g++"); fi
        if ! command -v cmake >/dev/null 2>&1; then MISSING_PKGS+=("cmake"); fi
        if ! command -v make >/dev/null 2>&1; then MISSING_PKGS+=("make"); fi
        if [ ${#MISSING_PKGS[@]} -ne 0 ]; then
            stop_spinner
            echo "Eksik derleme araçları: ${MISSING_PKGS[*]}. Kuruluyor..."
            if [[ "$BASE_DISTRO" == "arch" ]]; then
                run_arch_pacman_install base-devel cmake
            elif [[ "$BASE_DISTRO" == "fedora" ]]; then
                caelestia_sudo dnf install -y gcc-c++ cmake make
            elif [[ "$BASE_DISTRO" == "debian" ]]; then
                caelestia_sudo apt-get update && caelestia_sudo apt-get install -y build-essential g++ cmake make
            else
                echo "Derleme araçları otomatik kurulamadı. Lütfen elle kurun: ${MISSING_PKGS[*]}"
                exit 1
            fi
            start_spinner
        fi

        BUILD_DIR="$BUNDLE_DIR/installer/build"
        BUILD_LOG="$(mktemp "${TMPDIR:-/tmp}/caelestia-build.XXXXXX.log")"
        # Configure from a clean directory: cmake bakes absolute source paths into
        # CMakeCache.txt and refuses to configure over a cache naming a different tree.
        # One checkout routinely has two names here - ~/Desktop/caelestia-kwin and
        # /mnt/c/.../caelestia-kwin are the same tree - and reusing that cache fails the
        # build outright instead of falling back to anything.
        rm -rf "$BUILD_DIR"
        mkdir -p "$BUILD_DIR"
        (
            cd "$BUILD_DIR" || exit 1
            cmake -DCMAKE_BUILD_TYPE=Release "$BUNDLE_DIR/installer/tui" >"$BUILD_LOG" 2>&1 || exit 1
            make -j"$(nproc 2>/dev/null || echo 1)" >>"$BUILD_LOG" 2>&1 || exit 1
        ) || {
            stop_spinner
            echo "[FATAL] Caelestia kurulum programı derlenemedi." >&2
            echo "--- derleme günlüğü (son 60 satır) ---"
            tail -n 60 "$BUILD_LOG" 2>/dev/null || cat "$BUILD_LOG" 2>/dev/null
            echo "--- derleme günlüğü sonu ---"
            echo "Günlüğün tamamı şuraya kaydedildi: $BUILD_LOG"
            exit 1
        }

        stop_spinner
        rm -f "$BIN"
        cp "$BUILD_DIR/caelestia-install" "$BIN" || {
            echo "[FATAL] Derlenen Caelestia kurulum programı $BIN konumuna kopyalanamadı." >&2
            exit 1
        }
        echo "$(tui_version)" > "$STAMP"
    fi
fi

cleanup_install_state() {
    stty sane 2>/dev/null || true
    kill "${SPINNER_PID:-}" 2>/dev/null || true
    rm -f "${BUILD_LOG:-}" "${ERR_LOG:-}" 2>/dev/null || true
    tput cnorm 2>/dev/null || true
    printf '\033[0m\033[?1049l\033[?25h' 2>/dev/null || true

    local inhibit_dir="${XDG_RUNTIME_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}}/caelestia"
    local inhibit_pid="$inhibit_dir/inhibit.pid"
    local kde_cookie="$inhibit_dir/kde_inhibit.cookie"
    if [[ -f "$inhibit_pid" ]]; then
        local pid
        pid="$(cat "$inhibit_pid")"
        if [[ -r "/proc/$pid/cmdline" ]] &&
            tr '\0' ' ' <"/proc/$pid/cmdline" | grep -q systemd-inhibit; then
            kill -9 "$pid" 2>/dev/null || true
        fi
    fi
    if [[ -f "$kde_cookie" ]]; then
        qdbus6 org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.UnInhibit "$(cat "$kde_cookie")" 2>/dev/null || true
    fi
    rm -f "$inhibit_pid" "$kde_cookie"
}
trap cleanup_install_state EXIT

if [[ ! -x "$BIN" ]]; then
    echo ""
    echo "============================================================"
    echo "  ÖLÜMCÜL HATA: Kurulum programı dosyası yok: $BIN"
    echo "  C++ derlemesi büyük olasılıkla başarısız oldu — g++, cmake ve make’i denetleyin."
    echo "============================================================"
    echo ""
    echo "Bu pencereyi kapatmak için Enter’a basın..."
    read -r
    exit 1
fi

_installer_start=$(date +%s)
# Under set -e a plain invocation would kill this script on the installer's first
# non-zero exit, making the diagnostic block below unreachable exactly when it matters.
ERR_LOG="$(mktemp "${TMPDIR:-/tmp}/caelestia-installer-err.XXXXXX.log")"
_exit_code=0
"$BIN" "$@" 2>"$ERR_LOG" || _exit_code=$?
_installer_elapsed=$(($(date +%s) - _installer_start))

_reached_done=0
if grep -q '\[installer\] done (success)' "$ERR_LOG" 2>/dev/null; then
    _reached_done=1
fi

_show_diagnostic=0
_diag_title=""

if [[ $_exit_code -ne 0 ]]; then
    _show_diagnostic=1
    _diag_title="KURULUM BAŞARISIZ OLDU (çıkış kodu: $_exit_code)"
elif [[ $_reached_done -eq 0 ]]; then
    _show_diagnostic=1
    if [[ $_installer_elapsed -lt 3 ]]; then
        _diag_title="KURULUM ERKEN SONLANDI (${_installer_elapsed} sn çalıştı, çıkış 0)"
    else
        _diag_title="KURULUM BEKLENMEDİK ŞEKİLDE SONLANDI (tamamlanma işareti yok)"
    fi
fi

if [[ $_show_diagnostic -eq 1 ]]; then
    stty sane 2>/dev/null || true
    tput cnorm 2>/dev/null || true
    printf '\033[0m\033[?1049l\033[?25h' 2>/dev/null || true

    echo ""
    echo "============================================================"
    echo "  $_diag_title"
    echo "============================================================"
    echo ""

    if [[ -s "$ERR_LOG" ]]; then
        echo "--- stderr çıktısı ---"
        cat "$ERR_LOG"
        echo "--- stderr sonu ------"
        echo ""
    else
        echo "(stderr çıktısı yakalanmadı)"
        echo ""
    fi

    if [[ $_exit_code -eq 139 ]]; then
        echo "Çıkış kodu 139 = SIGSEGV (bölütleme hatası / bellek çökmesi)."
    elif [[ $_exit_code -eq 127 ]]; then
        echo "Çıkış kodu 127 = komut bulunamadı (eksik paylaşımlı kitaplık ya da program)."
    elif [[ $_exit_code -eq 134 ]] || [[ $_exit_code -eq 135 ]]; then
        echo "Çıkış kodu $_exit_code = SIGABRT (durduruldu, olası doğrulama hatası)."
    elif [[ $_exit_code -eq 0 ]] && [[ $_reached_done -eq 0 ]]; then
        echo "Program temiz biçimde çıktı (kod 0) ama özet ekranına hiç ulaşmadı."
        echo "Bu genellikle 6. aşamadan önce erken döndüğü anlamına gelir."
    fi
    echo ""

    echo "Bu pencereyi kapatmak için Enter’a basın..."
    read -r
fi

exit $_exit_code
