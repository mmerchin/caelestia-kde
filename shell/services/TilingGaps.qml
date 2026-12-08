pragma Singleton

import Quickshell
import Quickshell.Io
import qs.utils

// The gaps Plasmyr leaves around and between tiled windows, read from kwinrc.
// The desktop widget grid follows them, so widgets line up with the windows
// that cover them.
Singleton {
    id: root

    property bool enabled: false
    property int left: 0
    property int right: 0
    property int top: 0
    property int bottom: 0
    property int between: 0

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config"}/kwinrc`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const values = {};
            let enabled = false;
            let group = "";
            for (const raw of text().split("\n")) {
                const line = raw.trim();
                if (line.startsWith("[")) {
                    group = line;
                    continue;
                }
                const eq = line.indexOf("=");
                if (eq < 0)
                    continue;
                const key = line.substring(0, eq);
                const value = line.substring(eq + 1).trim();
                if (group === "[Plugins]" && key === "plasmyrEnabled")
                    enabled = value === "true";
                else if (group === "[Script-plasmyr]" && key.startsWith("screenGap"))
                    values[key] = parseInt(value) || 0;
            }
            // Plasmyr's own defaults are 0.
            root.enabled = enabled;
            root.left = values.screenGapLeft ?? 0;
            root.right = values.screenGapRight ?? 0;
            root.top = values.screenGapTop ?? 0;
            root.bottom = values.screenGapBottom ?? 0;
            root.between = values.screenGapBetween ?? 0;
        }
    }
}
