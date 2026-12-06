#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QML="$REPO_ROOT/shell/modules/Shortcuts.qml"
DEFAULTS="$REPO_ROOT/shell/plugin/src/Caelestia/Config/keybindsdefaults.hpp"

# Repeater cannot be used here: Scope is not an Item, so the delegate objects
# (Loaders registering Caelestia.GlobalShortcut) must be parented by an
# Instantiator to stay alive. The ids that look like typos stay exactly as the Plasmyr
# kwinscript registers them — its contents/ui/shortcuts.qml registers "PlasmyrgrowWidth",
# "PlasmyrtoggleDock" and "PlasmyrTreeColumnLayout" verbatim (all inherited from
# Krohnkite), so re-spelling them in the repo catalogue's style would silently no-op.

SHORTCUT_COUNT=59

model_entries() {
    grep '^[[:space:]]*{ name: "plasmyr' "$QML"
}

model_ids() {
    model_entries | grep -oP 'action: "\K[^"]+'
}

model_names() {
    model_entries | grep -oP 'name: "\Kplasmyr[A-Za-z]+'
}

test_the_table_drives_one_instantiator_delegate() {
    local qml
    qml="$(cat "$QML")"

    assert_contains "$qml" 'readonly property var plasmyrShortcuts: [' "the shortcut table should exist"
    assert_contains "$qml" 'Instantiator {' "the table should be instantiated"
    assert_contains "$qml" 'model: root.plasmyrShortcuts' "the instantiator should read the table"
    assert_contains "$qml" 'required property var modelData' "the delegate should take its entry as modelData"

    assert_eq "1" "$(printf '%s\n' "$qml" | grep -c 'delegate: CustomShortcut {')" \
        "exactly one CustomShortcut delegate should exist for the whole table"
    assert_eq "1" "$(printf '%s\n' "$qml" | grep -c 'invokeShortcut')" \
        "the qdbus invokeShortcut call should be built in exactly one place"
    assert_eq "$SHORTCUT_COUNT" "$(printf '%s\n' "$qml" | grep -c 'name: "plasmyr')" \
        "plasmyr shortcut names should exist only as the table entries"
    assert_not_contains "$qml" 'name: "krohnkite' "no shortcut should keep the Krohnkite name"

    assert_eq "$SHORTCUT_COUNT" "$(model_entries | wc -l)" "the table should hold all $SHORTCUT_COUNT plasmyr shortcuts"
}

test_no_plasmyr_action_id_appears_twice() {
    local dup
    dup="$(model_ids | sort | uniq -d)"
    assert_eq "" "$dup" "every action id should appear exactly once in the table"

    local id total outside_comments
    while IFS= read -r id; do
        total="$(grep -oF "$id" "$QML" | wc -l)"
        outside_comments="$(grep -v '^[[:space:]]*//' "$QML" | grep -oP "\b${id}\b" | wc -l)"
        assert_eq "1" "$outside_comments" "$id should appear once outside comments (found $total with comments)"
    done < <(model_ids)
}

test_the_suspicious_ids_are_intentionally_preserved() {
    local qml
    qml="$(cat "$QML")"

    # Not our typos: these are the ids the Plasmyr kwinscript itself registers.
    assert_eq "1" "$(printf '%s\n' "$qml" | grep -cF 'action: "PlasmyrgrowWidth"')" \
        "the growWidth id must keep the kwinscript's lowercase casing"
    assert_eq "1" "$(printf '%s\n' "$qml" | grep -cF 'action: "PlasmyrtoggleDock"')" \
        "the toggleDock id must keep the kwinscript's lowercase casing"
    assert_eq "1" "$(printf '%s\n' "$qml" | grep -cF 'action: "PlasmyrTreeColumnLayout"')" \
        "the three-column layout id must keep the kwinscript's spelling"
    assert_not_contains "$qml" 'action: "PlasmyrGrowWidth"' "the catalogue-cased growWidth variant must not be invented"
    assert_not_contains "$qml" 'action: "PlasmyrToggleDock"' "the catalogue-cased toggleDock variant must not be invented"
    assert_not_contains "$qml" 'action: "PlasmyrThreeColumnLayout"' "the catalogue-spelled three-column id must not be invented"
    assert_not_contains "$qml" 'action: "Krohnkite' "no action may still name Krohnkite"
    assert_contains "$qml" "contents/ui/shortcuts.qml" "the file should document where the ids were verified"
}

test_the_table_matches_the_plugin_default_keybinds() {
    local catalogue model
    catalogue="$(paste -d'|' \
        <(grep -oP 'QStringLiteral\("\Kplasmyr[A-Za-z]+(?="\), QStringLiteral)' "$DEFAULTS") \
        <(grep -oP 'QStringLiteral\("plasmyr[A-Za-z]+"\), QStringLiteral\("\K[^"]*(?="\))' "$DEFAULTS") \
        | sort)"
    model="$(paste -d'|' \
        <(model_names) \
        <(model_entries | grep -oP 'key: "\K[^"]*(?=" \})') | sort)"

    assert_eq "$catalogue" "$model" "model name|default-key pairs should mirror keybindsdefaults.hpp"
    assert_file_not_contains "$DEFAULTS" 'QStringLiteral("krohnkite' "the catalogue should not keep Krohnkite names"
}

test_the_fullscreen_ipc_guards_read_a_live_source() {
    local qml
    qml="$(cat "$QML")"

    assert_contains "$qml" 'readonly property bool hasFullscreen: Kwin.hasFullscreen()' \
        "hasFullscreen should read the Kwin service like NotifData does"
    assert_not_contains "$qml" 'hasFullscreen: false' "hasFullscreen must not be hardcoded off"
}

# A language-dependent value in the table resets the Instantiator on every language
# change: the delegates are recreated after their replacements registered, and
# KGlobalAccel deactivates the actions, so the tiling keybinds stay dead until the
# shell restarts. Descriptions are translated in the delegate instead.
test_the_table_stays_out_of_the_translation_system() {
    assert_eq "0" "$(model_entries | grep -c 'qsTr(')" \
        "the instantiator model must not translate its descriptions"
    assert_eq "$SHORTCUT_COUNT" "$(model_entries | grep -c 'QT_TR_NOOP(')" \
        "every description should be marked for extraction instead"
    assert_file_contains "$QML" 'description: qsTr(modelData.description)' \
        "the delegate should translate the extracted source text"
}

run_tests
