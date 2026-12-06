pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property string setupScript: Quickshell.shellPath("scripts/plasmyr_setup.sh")
    property bool updateAvailable: false
    property bool updating: false
    property string latestVersion: ""

    property list<MenuItem> layoutItems: [
        MenuItem { text: qsTr("BTree"); visible: PlasmyrConfig.binaryTreeLayoutEnabled },
        MenuItem { text: qsTr("Monocle"); visible: PlasmyrConfig.monocleLayoutEnabled },
        MenuItem { text: qsTr("Floating"); visible: PlasmyrConfig.floatingLayoutEnabled },
        MenuItem { text: qsTr("Quarter"); visible: PlasmyrConfig.quarterLayoutEnabled },
        MenuItem { text: qsTr("Spread"); visible: PlasmyrConfig.spreadLayoutEnabled },
        MenuItem { text: qsTr("Stacked"); visible: PlasmyrConfig.stackedLayoutEnabled },
        MenuItem { text: qsTr("Stair"); visible: PlasmyrConfig.stairLayoutEnabled },
        MenuItem { text: qsTr("Columns"); visible: PlasmyrConfig.columnsLayoutEnabled },
        MenuItem { text: qsTr("Three Column"); visible: PlasmyrConfig.threeColumnLayoutEnabled },
        MenuItem { text: qsTr("Spiral"); visible: PlasmyrConfig.spiralLayoutEnabled },
        MenuItem { text: qsTr("Tile"); visible: PlasmyrConfig.tileLayoutEnabled },
        MenuItem { text: qsTr("Cascade"); visible: PlasmyrConfig.cascadeLayoutEnabled },
        MenuItem { text: qsTr("Scrolling"); visible: PlasmyrConfig.scrollingLayoutEnabled }
    ]
    property list<string> layoutValues: [
        "BTree", "Monocle", "Floating", "Quarter", "Spread",
        "Stacked", "Stair", "Columns", "ThreeColumn", "Spiral", "Tile",
        "Cascade", "Scrolling"
    ]
    // The KWin shortcut each layout is selected with. Plasmyr registers the three-column
    // layout as "PlasmyrTreeColumnLayout", so the id is spelled out rather than built.
    readonly property var layoutActions: ({
            "BTree": "PlasmyrBTreeLayout",
            "Monocle": "PlasmyrMonocleLayout",
            "Floating": "PlasmyrFloatingLayout",
            "Quarter": "PlasmyrQuarterLayout",
            "Spread": "PlasmyrSpreadLayout",
            "Stacked": "PlasmyrStackedLayout",
            "Stair": "PlasmyrStairLayout",
            "Columns": "PlasmyrColumnsLayout",
            "ThreeColumn": "PlasmyrTreeColumnLayout",
            "Spiral": "PlasmyrSpiralLayout",
            "Tile": "PlasmyrTileLayout",
            "Cascade": "PlasmyrCascadeLayout",
            "Scrolling": "PlasmyrScrollingLayout"
        })
    // Plasmyr's own settings app covers everything this page does not: the other layout
    // options, the window decoration and the effects.
    readonly property DesktopEntry settingsApp: DesktopEntries.applications.values.find(e => e.id === "org.plasmyr.settings") ?? null

    function checkForUpdates(): void {
        if (!checkProc.running)
            checkProc.running = true;
    }

    function triggerUpdate(): void {
        if (!root.updating && !updateProc.running) {
            root.updating = true;
            updateProc.running = true;
        }
    }

    title: qsTr("Window Tiling")
    isSubPage: true

    headerActions: [
        IconTextButton {
            visible: root.updateAvailable
            text: root.updating ? qsTr("Updating...") : (root.latestVersion !== "" ? qsTr("Update Plasmyr (%1)").arg(root.latestVersion) : qsTr("Update Plasmyr"))
            icon: "update"
            type: TextButton.Filled
            enabled: !root.updating
            onClicked: root.triggerUpdate()
        }
    ]

    Component.onCompleted: {
        root.checkForUpdates();
    }

    resources: [
        Process {
            id: checkProc

            command: ["bash", root.setupScript, "--check-update"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const out = text.trim();
                    if (out !== "") {
                        try {
                            const info = JSON.parse(out);
                            root.updateAvailable = Boolean(info.update_available);
                            root.latestVersion = info.latest || "";
                        } catch (e) {
                            root.updateAvailable = false;
                        }
                    }
                }
            }
        },

        Process {
            id: updateProc

            command: ["bash", root.setupScript, "--update"]
            onExited: exitCode => {
                root.updating = false;
                if (exitCode === 0) {
                    root.updateAvailable = false;
                    root.checkForUpdates();
                }
            }
        },

        Process {
            id: installProc

            command: ["bash", root.setupScript, "--install"]
            onExited: exitCode => {
                if (exitCode === 0)
                    root.checkForUpdates();
            }
        },

        Process {
            id: disableProc

            command: ["bash", root.setupScript, "--disable"]
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ToggleRow {
            Layout.fillWidth: true
            first: true
            text: qsTr("Window Tiling")
            subtext: qsTr("Automatically tile windows using Plasmyr")
            checked: Config.general.plasmyrEnabled
            onToggled: {
                GlobalConfig.general.plasmyrEnabled = checked;
                GlobalConfig.save();
                if (checked) {
                    installProc.running = true;
                } else {
                    disableProc.running = true;
                }
            }
        }

        SelectRow {
            label: qsTr("Switch Layout")
            subtext: qsTr("Triggers the KWin shortcut to switch layout")
            menuItems: root.layoutItems
            active: {
                let idx = root.layoutValues.indexOf(Config.general.plasmyrLastLayout);
                return idx >= 0 ? root.layoutItems[idx] : null;
            }
            fallbackText: qsTr("Select Layout...")
            fallbackIcon: "dashboard"
            onSelected: item => {
                let layoutName = root.layoutValues[root.layoutItems.indexOf(item)];
                GlobalConfig.general.plasmyrLastLayout = layoutName;
                GlobalConfig.save();
                Quickshell.execDetached(["qdbus6", "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component.invokeShortcut", root.layoutActions[layoutName]]);
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            last: true
            text: qsTr("Magic Lamp Minimize")
            subtext: qsTr("Enable the magic lamp effect when minimizing windows")
            reset: ({
                node: GlobalConfig.general,
                setting: "magicLampEnabled"
            })
            checked: Config.general.magicLampEnabled
            onToggled: {
                GlobalConfig.general.magicLampEnabled = checked;
                GlobalConfig.save();
                Quickshell.execDetached(["bash", "-c", `
                    kwriteconfig6 --file kwinrc --group "Plugins" --key "magiclampEnabled" "${checked ? 'true' : 'false'}" 2>/dev/null || true
                    if [[ "${checked ? 'true' : 'false'}" == "true" ]]; then
                        kwriteconfig6 --file kwinrc --group "Plugins" --key "squashEnabled" "false" 2>/dev/null || true
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "squash" 2>/dev/null || true
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect "magiclamp" 2>/dev/null || true
                    else
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "magiclamp" 2>/dev/null || true
                    fi
                    qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
                `]);
            }
        }

        PlasmyrPreview {
            Layout.fillWidth: true
            layout: Config.general.plasmyrLastLayout
            gapBetween: PlasmyrConfig.screenGapBetween
            gapTop: PlasmyrConfig.screenGapTop
            gapBottom: PlasmyrConfig.screenGapBottom
            gapLeft: PlasmyrConfig.screenGapLeft
            gapRight: PlasmyrConfig.screenGapRight
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium

            SectionHeader {
                Layout.fillWidth: true
                Layout.topMargin: 0
                text: qsTr("Gaps")
                first: true
            }

            IconButton {
                icon: "settings_backup_restore"
                type: IconButton.Text
                Layout.alignment: Qt.AlignBottom
                onClicked: {
                    PlasmyrConfig.screenGapBetween = 4
                    PlasmyrConfig.screenGapTop = 4
                    PlasmyrConfig.screenGapBottom = 4
                    PlasmyrConfig.screenGapLeft = 4
                    PlasmyrConfig.screenGapRight = 4
                }
            }
        }

        StepperRow {
            first: true
            label: qsTr("Gap Between Windows")
            subtext: qsTr("Space between tiled windows")
            from: 0
            to: 80
            value: PlasmyrConfig.screenGapBetween
            onMoved: v => PlasmyrConfig.screenGapBetween = v
        }

        StepperRow {
            label: qsTr("Top Gap")
            subtext: qsTr("Distance from the top screen edge")
            from: 0
            to: 80
            value: PlasmyrConfig.screenGapTop
            onMoved: v => PlasmyrConfig.screenGapTop = v
        }

        StepperRow {
            label: qsTr("Bottom Gap")
            subtext: qsTr("Distance from the bottom screen edge")
            from: 0
            to: 80
            value: PlasmyrConfig.screenGapBottom
            onMoved: v => PlasmyrConfig.screenGapBottom = v
        }

        StepperRow {
            label: qsTr("Left Gap")
            subtext: qsTr("Distance from the left screen edge")
            from: 0
            to: 80
            value: PlasmyrConfig.screenGapLeft
            onMoved: v => PlasmyrConfig.screenGapLeft = v
        }

        StepperRow {
            last: true
            label: qsTr("Right Gap")
            subtext: qsTr("Distance from the right screen edge")
            from: 0
            to: 80
            value: PlasmyrConfig.screenGapRight
            onMoved: v => PlasmyrConfig.screenGapRight = v
        }

        SectionHeader {
            Layout.topMargin: Tokens.spacing.medium
            text: qsTr("Ignored Window Classes")
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: colLayout.implicitHeight + colLayout.anchors.margins * 2

            ColumnLayout {
                id: colLayout

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Window Classes")
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Comma separated list of classes to not tile (e.g. quickshell,krunner)")
                        color: Colours.palette.m3onSurfaceVariant
                        font: NexusStyle.secondaryFont
                        wrapMode: Text.Wrap
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    Layout.topMargin: Tokens.spacing.small
                    radius: Tokens.rounding.small
                    color: Colours.layer(Colours.palette.m3surfaceVariant, 2)

                    StyledTextField {
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.medium
                        anchors.rightMargin: Tokens.padding.medium
                        verticalAlignment: TextInput.AlignVCenter
                        color: Colours.palette.m3onSurface
                        placeholderText: "krunner,yakuake,spectacle..."
                        text: PlasmyrConfig.ignoreClass
                        onAccepted: PlasmyrConfig.ignoreClass = text
                    }
                }
            }
        }

        SectionHeader {
            Layout.topMargin: Tokens.spacing.medium
            text: qsTr("Enabled Layouts")
        }

        ToggleRow {
            first: true
            text: qsTr("Binary Tree")
            subtext: qsTr("Splits the screen in half recursively")
            checked: PlasmyrConfig.binaryTreeLayoutEnabled
            onToggled: PlasmyrConfig.binaryTreeLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Floating")
            subtext: qsTr("Windows are placed freely, without tiling")
            checked: PlasmyrConfig.floatingLayoutEnabled
            onToggled: PlasmyrConfig.floatingLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Monocle")
            subtext: qsTr("Displays one window maximized at a time")
            checked: PlasmyrConfig.monocleLayoutEnabled
            onToggled: PlasmyrConfig.monocleLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Quarter")
            subtext: qsTr("Tiles windows into four equal quarters")
            checked: PlasmyrConfig.quarterLayoutEnabled
            onToggled: PlasmyrConfig.quarterLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Spiral")
            subtext: qsTr("Tiles windows in an inward-spiraling pattern")
            checked: PlasmyrConfig.spiralLayoutEnabled
            onToggled: PlasmyrConfig.spiralLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Spread")
            subtext: qsTr("Evenly spreads all windows across the screen")
            checked: PlasmyrConfig.spreadLayoutEnabled
            onToggled: PlasmyrConfig.spreadLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Stacked")
            subtext: qsTr("One main window with the rest stacked below or beside")
            checked: PlasmyrConfig.stackedLayoutEnabled
            onToggled: PlasmyrConfig.stackedLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Stair")
            subtext: qsTr("Tiles windows descending like a staircase")
            checked: PlasmyrConfig.stairLayoutEnabled
            onToggled: PlasmyrConfig.stairLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Three Column")
            subtext: qsTr("Splits the screen into three vertical columns")
            checked: PlasmyrConfig.threeColumnLayoutEnabled
            onToggled: PlasmyrConfig.threeColumnLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Tile")
            subtext: qsTr("Standard master and stack tiling layout")
            checked: PlasmyrConfig.tileLayoutEnabled
            onToggled: PlasmyrConfig.tileLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Cascade")
            subtext: qsTr("Windows overlap sequentially like a waterfall")
            checked: PlasmyrConfig.cascadeLayoutEnabled
            onToggled: PlasmyrConfig.cascadeLayoutEnabled = checked
        }

        ToggleRow {
            text: qsTr("Columns")
            subtext: qsTr("Splits the screen into equal vertical columns")
            checked: PlasmyrConfig.columnsLayoutEnabled
            onToggled: PlasmyrConfig.columnsLayoutEnabled = checked
        }

        ToggleRow {
            last: true
            text: qsTr("Scrolling")
            subtext: qsTr("Windows sit in columns on a strip that scrolls sideways")
            checked: PlasmyrConfig.scrollingLayoutEnabled
            onToggled: PlasmyrConfig.scrollingLayoutEnabled = checked
        }

        SectionHeader {
            Layout.topMargin: Tokens.spacing.medium
            text: qsTr("More Settings")
        }

        RowButton {
            first: true
            last: true
            icon: "tune"
            trailingIcon: "open_in_new"
            text: qsTr("Plasmyr Settings")
            subtext: root.settingsApp !== null ? qsTr("Open the Plasmyr settings app for every other tiling, decoration and effect option") : qsTr("The Plasmyr settings app is not installed")
            disabled: root.settingsApp === null
            onClicked: {
                if (root.settingsApp)
                    Launch.launchEntry(root.settingsApp);
            }
        }
    }
}
