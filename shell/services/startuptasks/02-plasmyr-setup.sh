#!/usr/bin/env bash

# Window classes Plasmyr leaves untiled. Plasmyr, like the Krohnkite it forks, compares
# an entry against the window class and the resource name exactly, ignoring case, so an app that can
# report either the bare name or the reverse-DNS class gets both spellings. The
# entries from org.pulseaudio.pavucontrol on are the dialog and settings classes
# upstream Hyprland floats. The order is upstream's and is kept: a run only ever
# appends the entries the list does not already hold.
IGNORE_CLASSES=(
    krunner
    yakuake
    spectacle
    kded5
    xwaylandvideobridge
    plasmashell
    ksplashqml
    org.kde.plasmashell
    org.kde.polkit-kde-authentication-agent-1
    quickshell
    org.quickshell
    org.pulseaudio.pavucontrol
    com.saivert.pwvucontrol
    yad
    yad-icon-browser
    system-config-printer
    nwg-look
    org.gnome.Settings
    org.gnome.FileRoller
    file-roller
    blueman-manager
    guifetch
    wev
    zenity
    feh
    imv
    swappy
)

# Membership is an exact comparison of one comma-separated entry, the way Plasmyr
# compares a class. A substring or word-boundary match is looser than that: it would
# count my-wev-app as wev, and it would let org.quickshell stand in for the bare
# quickshell the list needs.
has_ignore_class() {
    local entry
    while IFS= read -r entry; do
        # Spaces are dropped first: a hand-edited list may carry them around a comma,
        # and no window class contains one.
        if [[ "${entry//[[:space:]]/}" == "$2" ]]; then
            return 0
        fi
    done < <(printf '%s\n' "$1" | tr ',' '\n')
    return 1
}

# The default, and any list the user already customized, gain only the entries they
# are missing. The comparison is exact, so a list holding org.quickshell still gains
# the bare quickshell. The write stays unconditional so a shell start re-asserts it.
GROUP=Script-plasmyr
UNSET="__caelestia_unset__"

# Plasmyr users already keep their own settings in this group, so nothing here overwrites a
# key that is set: a missing key gains Caelestia's default and every other key is left as
# it is.
read_key() {
    kreadconfig6 --file kwinrc --group "$GROUP" --key "$1" --default "$UNSET" 2>/dev/null || printf '%s\n' "$UNSET"
}

CHANGED=false

write_default() {
    if [[ "$(read_key "$1")" == "$UNSET" ]]; then
        kwriteconfig6 --file kwinrc --group "$GROUP" --key "$1" "$2"
        CHANGED=true
    fi
}

# The default, and any list the user already customized, gain only the entries they are
# missing. The comparison is exact, so a list holding org.quickshell still gains the bare
# quickshell.
IGNORE_CLASS="$(read_key ignoreClass)"
[[ "$IGNORE_CLASS" == "$UNSET" ]] && IGNORE_CLASS=""
NEW_IGNORE="$IGNORE_CLASS"
for class in "${IGNORE_CLASSES[@]}"; do
    if ! has_ignore_class "$NEW_IGNORE" "$class"; then
        NEW_IGNORE="${NEW_IGNORE:+$NEW_IGNORE,}$class"
    fi
done
if [[ "$NEW_IGNORE" != "$IGNORE_CLASS" ]]; then
    kwriteconfig6 --file kwinrc --group "$GROUP" --key ignoreClass "$NEW_IGNORE"
    CHANGED=true
fi

# Default tiling gaps, for the edges nobody has set.
write_default screenGapBetween 10
write_default screenGapBottom 4
write_default screenGapLeft 4
write_default screenGapRight 4
write_default screenGapTop 4

# Binary tree first and floating second, the rest off - but only for a user who has never
# chosen layouts: a single layout key of their own means the whole set is theirs.
LAYOUTS=(tile monocle threeColumn spiral quarter stacked columns spread floating stair binaryTree cascade scrolling)
layouts_untouched=true
for layout in "${LAYOUTS[@]}"; do
    if [[ "$(read_key "${layout}LayoutEnabled")" != "$UNSET" || "$(read_key "${layout}LayoutOrder")" != "$UNSET" ]]; then
        layouts_untouched=false
        break
    fi
done
if [[ "$layouts_untouched" == "true" ]]; then
    for layout in "${LAYOUTS[@]}"; do
        case "$layout" in
            binaryTree|floating) write_default "${layout}LayoutEnabled" true ;;
            *) write_default "${layout}LayoutEnabled" false ;;
        esac
    done
    write_default binaryTreeLayoutOrder 1
    write_default floatingLayoutOrder 2
fi

echo "StartupTasks: Eksik Plasmyr istisnaları, boşlukları ve yerleşimleri tamamlandı"

# Return 1 to indicate KWin reconfigure is needed
if [[ "$CHANGED" == "true" ]]; then
    exit 1
fi
exit 0
