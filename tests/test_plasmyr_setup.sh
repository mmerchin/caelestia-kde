#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETUP_SCRIPT="$REPO_ROOT/shell/scripts/plasmyr_setup.sh"
STARTUP_TASK="$REPO_ROOT/shell/services/startuptasks/02-plasmyr-setup.sh"
PLASMYR_LIB="$REPO_ROOT/scripts/lib/plasmyr.sh"

test_script_exists_and_is_executable() {
    [[ -f "$SETUP_SCRIPT" ]] || fail "setup script should exist at $SETUP_SCRIPT"
    [[ -x "$SETUP_SCRIPT" ]] || fail "setup script should be executable"
}

test_help_flag_displays_usage() {
    local output
    output="$(bash "$SETUP_SCRIPT" --help 2>&1)" || fail "setup script --help should exit with 0"
    assert_contains "$output" "Kullanım: plasmyr_setup.sh" "help output should include usage information"
}

# --status reaches the network for the branch head; offline it still has to answer.
test_status_outputs_valid_json() {
    local output
    output="$(bash "$SETUP_SCRIPT" --status 2>&1)" || fail "setup script --status should exit with 0"

    python3 -c '
import json, sys
data = json.loads(sys.argv[1])
for key in ["installed", "installed_rev", "latest", "update_available", "source"]:
    if key not in data:
        sys.exit(1)
' "$output" || fail "setup script --status must emit JSON containing installed, installed_rev, latest, update_available, source"
}

test_the_suite_is_built_from_its_repository() {
    assert_file_contains "$SETUP_SCRIPT" 'PLASMYR_REPO_URL="https://github.com/mmerchin/hyprkite.git"' \
        "Plasmyr should come from its own repository over HTTPS"
    assert_file_contains "$SETUP_SCRIPT" 'packaging/aur/PKGBUILD' \
        "on Arch the whole suite should be built from the repository's PKGBUILD"
    assert_file_contains "$SETUP_SCRIPT" 'PLASMYR_PKGNAME="plasmyr-git"' \
        "as the plasmyr-git package"
    assert_file_contains "$SETUP_SCRIPT" 'tools/build-kwinscript.sh' \
        "elsewhere the tiling script should be assembled the way the PKGBUILD does it"
    assert_file_not_contains "$SETUP_SCRIPT" 'makepkg -si' \
        "makepkg must not escalate on its own: only the finished package goes to pacman as root"
}

# Two tilers fighting over the same windows: enabling Plasmyr has to switch Krohnkite off.
test_enabling_plasmyr_disables_krohnkite() {
    local body
    body="$(extract_function "$SETUP_SCRIPT" do_enable)"
    assert_contains "$body" '"${KROHNKITE_SCRIPT_ID}Enabled" "false"' "krohnkiteEnabled must be written false"
    assert_contains "$body" '"${PLASMYR_SCRIPT_ID}Enabled" "true"' "and plasmyrEnabled true"
    assert_contains "$body" 'unloadScript "$KROHNKITE_SCRIPT_ID"' "with a running Krohnkite unloaded"
}

test_the_installer_reuses_the_setup_script() {
    assert_file_contains "$PLASMYR_LIB" 'shell/scripts/plasmyr_setup.sh' \
        "the installer should build Plasmyr through the same script Nexus runs"
    assert_file_contains "$PLASMYR_LIB" '--install-package' \
        "without touching kwinrc"
    assert_file_contains "$PLASMYR_LIB" 'pacman -Q plasmyr-git' \
        "and skip the build when the package is already installed"
}

test_the_decoration_step_keeps_plasmyr() {
    local script="$REPO_ROOT/scripts/04-deploy-kde.sh"
    assert_file_contains "$script" 'plasmyr_decoration_installed' \
        "the Darkly step should check for the Plasmyr decoration first"
    assert_file_contains "$script" '"library" "org.kde.plasmyr"' \
        "and keep org.kde.plasmyr as the decoration library"
}

# The startup task runs against a kwinrc of its own: it fills in what is missing and never
# rewrites what the user set.
startup_task_in() {
    XDG_CONFIG_HOME="$1" bash "$STARTUP_TASK" >/dev/null 2>&1
}

test_startup_task_fills_an_empty_group() {
    command -v kreadconfig6 >/dev/null 2>&1 || { skip_test "kreadconfig6 is not available"; return 0; }
    local tmp status
    tmp="$(new_tmpdir)"

    startup_task_in "$tmp"
    status=$?

    assert_status 1 "$status" "a first run changes kwinrc and asks for a reconfigure"
    assert_eq "10" "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key screenGapBetween)" \
        "the default gap should be written"
    assert_eq "true" "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key binaryTreeLayoutEnabled)" \
        "binary tree should be enabled for a user who never chose layouts"
    assert_contains "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key ignoreClass)" "quickshell" \
        "the shell's own windows should be left untiled"

    startup_task_in "$tmp"
    status=$?
    assert_status 0 "$status" "a second run has nothing left to fill in"
}

test_startup_task_keeps_the_users_settings() {
    command -v kreadconfig6 >/dev/null 2>&1 || { skip_test "kreadconfig6 is not available"; return 0; }
    local tmp
    tmp="$(new_tmpdir)"
    printf '[Script-plasmyr]\nscreenGapBetween=18\nspiralLayoutOrder=3\nignoreClass=steam,quickshell\n' > "$tmp/kwinrc"

    startup_task_in "$tmp"

    assert_eq "18" "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key screenGapBetween)" \
        "a gap the user set must survive"
    assert_eq "" "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key binaryTreeLayoutEnabled)" \
        "a user who chose layouts keeps their choice"
    assert_contains "$(XDG_CONFIG_HOME="$tmp" kreadconfig6 --file kwinrc --group Script-plasmyr --key ignoreClass)" "steam,quickshell,krunner" \
        "the ignore list should only be appended to"
}

run_tests
