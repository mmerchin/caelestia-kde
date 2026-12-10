import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components.misc
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.launcher.services

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Kwin.hasFullscreen()
    readonly property int workspaceCount: (Kwin.workspaces || []).length

    // `action` ids are the Plasmyr
    // kwinscript's own registrations (verified against its contents/ui/shortcuts.qml):
    // keep their exact casing (e.g. "PlasmyrgrowWidth", "PlasmyrTreeColumnLayout") or KWin will invoke actions
    // it never registered. `key` is the default binding ("" = unbound), overridden by
    // the user's keybinds.json.
    //
    // `description` stays untranslated on purpose: this array is the Instantiator's model,
    // so a qsTr() here would make the model depend on the active language. QML then
    // re-evaluates the model on every language change, the Instantiator recreates the
    // delegates, and KGlobalAccel deactivates the actions whose replacements already
    // registered - the keybinds stay dead until the shell restarts. The delegate
    // translates the extracted source text instead; QT_TR_NOOP() below is not a typo.
    readonly property var plasmyrShortcuts: [
        { name: "plasmyrFocusUp", description: QT_TR_NOOP("Focus the window above"), action: "PlasmyrFocusUp", key: "Meta+Up" },
        { name: "plasmyrFocusDown", description: QT_TR_NOOP("Focus the window below"), action: "PlasmyrFocusDown", key: "Meta+Down" },
        { name: "plasmyrFocusLeft", description: QT_TR_NOOP("Focus the window to the left"), action: "PlasmyrFocusLeft", key: "Meta+Left" },
        { name: "plasmyrFocusRight", description: QT_TR_NOOP("Focus the window to the right"), action: "PlasmyrFocusRight", key: "Meta+Right" },
        { name: "plasmyrShiftUp", description: QT_TR_NOOP("Move window up"), action: "PlasmyrShiftUp", key: "Meta+Shift+Up" },
        { name: "plasmyrShiftDown", description: QT_TR_NOOP("Move window down"), action: "PlasmyrShiftDown", key: "Meta+Shift+Down" },
        { name: "plasmyrShiftLeft", description: QT_TR_NOOP("Move window left"), action: "PlasmyrShiftLeft", key: "Meta+Shift+Left" },
        { name: "plasmyrShiftRight", description: QT_TR_NOOP("Move window right"), action: "PlasmyrShiftRight", key: "Meta+Shift+Right" },
        { name: "plasmyrCloseWindow", description: QT_TR_NOOP("Close current window"), action: "Window Close", key: "Meta+Q" },
        { name: "plasmyrFocusNext", description: QT_TR_NOOP("Focus next window"), action: "PlasmyrFocusNext", key: "" },
        { name: "plasmyrFocusPrev", description: QT_TR_NOOP("Focus previous window"), action: "PlasmyrFocusPrev", key: "" },
        { name: "plasmyrSetMaster", description: QT_TR_NOOP("Set active window as Master"), action: "PlasmyrSetMaster", key: "" },
        { name: "plasmyrNextLayout", description: QT_TR_NOOP("Switch to next layout"), action: "PlasmyrNextLayout", key: "" },
        { name: "plasmyrPreviousLayout", description: QT_TR_NOOP("Switch to previous layout"), action: "PlasmyrPreviousLayout", key: "" },
        { name: "plasmyrLayoutChooser", description: QT_TR_NOOP("Open the layout chooser"), action: "PlasmyrLayoutChooser", key: "" },
        { name: "plasmyrBTreeLayout", description: QT_TR_NOOP("Switch to BTree layout"), action: "PlasmyrBTreeLayout", key: "" },
        { name: "plasmyrMonocleLayout", description: QT_TR_NOOP("Switch to Monocle layout"), action: "PlasmyrMonocleLayout", key: "" },
        { name: "plasmyrFloatingLayout", description: QT_TR_NOOP("Switch to Floating layout"), action: "PlasmyrFloatingLayout", key: "" },
        { name: "plasmyrQuarterLayout", description: QT_TR_NOOP("Switch to Quarter layout"), action: "PlasmyrQuarterLayout", key: "" },
        { name: "plasmyrSpreadLayout", description: QT_TR_NOOP("Switch to Spread layout"), action: "PlasmyrSpreadLayout", key: "" },
        { name: "plasmyrStackedLayout", description: QT_TR_NOOP("Switch to Stacked layout"), action: "PlasmyrStackedLayout", key: "" },
        { name: "plasmyrStairLayout", description: QT_TR_NOOP("Switch to Stair layout"), action: "PlasmyrStairLayout", key: "" },
        { name: "plasmyrColumnsLayout", description: QT_TR_NOOP("Switch to Columns layout"), action: "PlasmyrColumnsLayout", key: "" },
        { name: "plasmyrThreeColumnLayout", description: QT_TR_NOOP("Switch to Three Column layout"), action: "PlasmyrTreeColumnLayout", key: "" },
        { name: "plasmyrSpiralLayout", description: QT_TR_NOOP("Switch to Spiral layout"), action: "PlasmyrSpiralLayout", key: "" },
        { name: "plasmyrTileLayout", description: QT_TR_NOOP("Switch to Tile layout"), action: "PlasmyrTileLayout", key: "" },
        { name: "plasmyrCascadeLayout", description: QT_TR_NOOP("Switch to Cascade layout"), action: "PlasmyrCascadeLayout", key: "" },
        { name: "plasmyrScrollingLayout", description: QT_TR_NOOP("Switch to Scrolling layout"), action: "PlasmyrScrollingLayout", key: "" },
        { name: "plasmyrGrowHeight", description: QT_TR_NOOP("Increase window height"), action: "PlasmyrGrowHeight", key: "" },
        { name: "plasmyrShrinkHeight", description: QT_TR_NOOP("Decrease window height"), action: "PlasmyrShrinkHeight", key: "" },
        { name: "plasmyrGrowWidth", description: QT_TR_NOOP("Increase window width"), action: "PlasmyrgrowWidth", key: "" },
        { name: "plasmyrShrinkWidth", description: QT_TR_NOOP("Decrease window width"), action: "PlasmyrShrinkWidth", key: "" },
        { name: "plasmyrIncreaseMaster", description: QT_TR_NOOP("Increase master area size"), action: "PlasmyrIncrease", key: "" },
        { name: "plasmyrDecreaseMaster", description: QT_TR_NOOP("Decrease master area size"), action: "PlasmyrDecrease", key: "" },
        { name: "plasmyrToggleFloat", description: QT_TR_NOOP("Toggle floating state"), action: "PlasmyrToggleFloat", key: "" },
        { name: "plasmyrFloatAll", description: QT_TR_NOOP("Toggle floating state for all"), action: "PlasmyrFloatAll", key: "" },
        { name: "plasmyrToggleFill", description: QT_TR_NOOP("Toggle fill for the active window"), action: "PlasmyrToggleFill", key: "" },
        { name: "plasmyrRotate", description: QT_TR_NOOP("Rotate the window layout"), action: "PlasmyrRotate", key: "" },
        { name: "plasmyrRotatePart", description: QT_TR_NOOP("Rotate windows within a part"), action: "PlasmyrRotatePart", key: "" },
        { name: "plasmyrToggleDock", description: QT_TR_NOOP("Toggle dock support"), action: "PlasmyrtoggleDock", key: "" },
        { name: "plasmyrSwapSplit", description: QT_TR_NOOP("Swap the two sides of the split"), action: "PlasmyrSwapSplit", key: "" },
        { name: "plasmyrTogglePseudotile", description: QT_TR_NOOP("Toggle pseudotiling for the active window"), action: "PlasmyrTogglePseudotile", key: "" },
        { name: "plasmyrMoveToRoot", description: QT_TR_NOOP("Move the active window to the root split"), action: "PlasmyrMoveToRoot", key: "" },
        { name: "plasmyrIncreaseSplitRatio", description: QT_TR_NOOP("Increase the split ratio"), action: "PlasmyrIncreaseSplitRatio", key: "" },
        { name: "plasmyrDecreaseSplitRatio", description: QT_TR_NOOP("Decrease the split ratio"), action: "PlasmyrDecreaseSplitRatio", key: "" },
        { name: "plasmyrPreselectLeft", description: QT_TR_NOOP("Open the next window to the left"), action: "PlasmyrPreselectLeft", key: "" },
        { name: "plasmyrPreselectRight", description: QT_TR_NOOP("Open the next window to the right"), action: "PlasmyrPreselectRight", key: "" },
        { name: "plasmyrPreselectUp", description: QT_TR_NOOP("Open the next window above"), action: "PlasmyrPreselectUp", key: "" },
        { name: "plasmyrPreselectDown", description: QT_TR_NOOP("Open the next window below"), action: "PlasmyrPreselectDown", key: "" },
        { name: "plasmyrPreselectClear", description: QT_TR_NOOP("Clear the split preselection"), action: "PlasmyrPreselectClear", key: "" },
        { name: "plasmyrScrollingCenterColumn", description: QT_TR_NOOP("Center the active column"), action: "PlasmyrScrollingCenterColumn", key: "" },
        { name: "plasmyrScrollingFitActive", description: QT_TR_NOOP("Fit the active column to the screen"), action: "PlasmyrScrollingFitActive", key: "" },
        { name: "plasmyrScrollingFitVisible", description: QT_TR_NOOP("Fit the visible columns to the screen"), action: "PlasmyrScrollingFitVisible", key: "" },
        { name: "plasmyrScrollingFitAll", description: QT_TR_NOOP("Fit all columns to the screen"), action: "PlasmyrScrollingFitAll", key: "" },
        { name: "plasmyrScrollingPromote", description: QT_TR_NOOP("Promote the active window to its own column"), action: "PlasmyrScrollingPromote", key: "" },
        { name: "plasmyrScrollingConsumeOrExpelLeft", description: QT_TR_NOOP("Move the window into or out of the left column"), action: "PlasmyrScrollingConsumeOrExpelLeft", key: "" },
        { name: "plasmyrScrollingConsumeOrExpelRight", description: QT_TR_NOOP("Move the window into or out of the right column"), action: "PlasmyrScrollingConsumeOrExpelRight", key: "" },
        { name: "plasmyrScrollingSwapColumnLeft", description: QT_TR_NOOP("Swap the active column with the one on the left"), action: "PlasmyrScrollingSwapColumnLeft", key: "" },
        { name: "plasmyrScrollingSwapColumnRight", description: QT_TR_NOOP("Swap the active column with the one on the right"), action: "PlasmyrScrollingSwapColumnRight", key: "" }
    ]

    /// One "move window to workspace" shortcut per desktop. Rows are added and removed one at a
    /// time: replacing the whole model would recreate every delegate, and KGlobalAccel then drops
    /// the actions whose replacements already registered (see plasmyrShortcuts above).
    function syncMoveToWorkspace(): void {
        while (moveToWorkspaceModel.count < root.workspaceCount)
            moveToWorkspaceModel.append({});
        while (moveToWorkspaceModel.count > root.workspaceCount)
            moveToWorkspaceModel.remove(moveToWorkspaceModel.count - 1);
    }

    onWorkspaceCountChanged: syncMoveToWorkspace()
    Component.onCompleted: {
        syncMoveToWorkspace();
        let _ = KeybindsModel;
        // Created now rather than on the first press, so the history starts here.
        _ = DesktopHistory;
        Logger.mark("shortcuts-ready");
    }

    // qmllint disable unresolved-type

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: qsTr("Open nexus")
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexusBack"
        description: qsTr("Go back in nexus")
        enabled: WindowFactory.openWindowActive
        onPressed: WindowFactory.goBack()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: qsTr("Toggle launcher, dashboard and osd")
        onPressed: {
            const v = Visibilities.getForActive();
            const open = !(Visibilities.launcherOpen || v.dashboard || v.osd || v.utilities);
            Visibilities.setDrawer("launcher", open);
            v.dashboard = v.osd = v.utilities = open;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: qsTr("Toggle dashboard")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            visibilities.dashboard = !visibilities.dashboard;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "overview"
        description: qsTr("Toggle overview")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            if (visibilities.overview) {
                Visibilities.setOverview(false);
            } else {
                if (Kwin.activeWindow && Kwin.activeWindow.address) {
                    Visibilities.preOverviewActiveWindowAddress = Kwin.activeWindow.address;
                } else {
                    Visibilities.preOverviewActiveWindowAddress = "";
                }
                Visibilities.setOverview(true);
            }
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lastWorkspace"
        description: qsTr("Switch to the last workspace")
        onPressed: DesktopHistory.toggle()
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshot"
        description: qsTr("Toggle screenshot overlay")
        onPressed: {
            regionSelector.screenshot();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "googleLens"
        description: qsTr("Toggle Google Lens search")
        onPressed: {
            regionSelector.search();
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "ocr"
        description: qsTr("Recognize text on screen")
        onPressed: {
            regionSelector.ocr();
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenRecording"
        description: qsTr("Toggle screen recording")
        onPressed: {
            if (Recorder.running) {
                if (Recorder.paused) {
                    Recorder.togglePause();
                } else {
                    Recorder.stop();
                }
            } else {
                Recorder.start();
            }
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"

        description: qsTr("Toggle session menu")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            visibilities.session = !visibilities.session;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: qsTr("Toggle launcher")
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted)
                Visibilities.toggleLauncher("");
            root.launcherInterrupted = false;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: qsTr("Interrupt launcher keybind")
        onPressed: root.launcherInterrupted = true
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: qsTr("Toggle sidebar")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            Visibilities.initialSidebarTab = "";
            visibilities.sidebar = !visibilities.sidebar;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "aiAssistant"
        description: qsTr("Toggle AI Assistant")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            Visibilities.initialSidebarTab = "ai";
            visibilities.sidebar = true;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: qsTr("Toggle utilities")
        onPressed: {
            const visibilities = Visibilities.getForActive();
            visibilities.utilities = !visibilities.utilities;
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "emoji"
        description: qsTr("Open emoji picker")
        onPressed: Visibilities.toggleLauncher("emoji")
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboard"
        description: qsTr("Open clipboard history")
        onPressed: Visibilities.toggleLauncher("clipboard")
    }

    Connections {
        function onModifierReleased(): void {
            if (Windows.isSwitching && Visibilities.launcherMode === "windows") {
                const switcherKey = (typeof KeybindsModel !== "undefined" && KeybindsModel.getKey("windowSwitcher")) || "Alt+Tab";
                if (!CUtils.isShortcutModifierPressed(switcherKey)) {
                    Windows.focusSelectedWindow();
                    Visibilities.closeLauncher();
                }
            }
        }

        target: CUtils
    }


    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "windowSwitcher"
        description: qsTr("Open window switcher")
        enabled: Config.tabSwitch.enabled
        onPressed: {
            if (Windows.isSwitching && Visibilities.launcherMode === "windows") {
                Windows.triggerCycleNext();
            } else {
                Windows.isSwitching = true;
                Windows.updateItems();
                Windows.selectedIndex = (Windows.items.length > 1) ? 1 : 0;
                Windows.refreshHighlight();
                Visibilities.openLauncher("windows");
            }
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "windowSwitcherReverse"
        description: qsTr("Open window switcher (reverse)")
        enabled: Config.tabSwitch.enabled
        onPressed: {
            if (Windows.isSwitching && Visibilities.launcherMode === "windows") {
                Windows.triggerCyclePrev();
            } else {
                Windows.isSwitching = true;
                Windows.updateItems();
                Windows.selectedIndex = (Windows.items.length > 1) ? Windows.items.length - 1 : 0;
                Windows.refreshHighlight();
                Visibilities.openLauncher("windows");
            }
        }
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "wallpaper"
        description: qsTr("Open wallpaper picker")
        onPressed: Visibilities.toggleLauncher("wallpaper")
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "skwd-wall"
        description: qsTr("Wallpaper (skwd-wall)")
        onPressed: Launch.exec(["sh", "-c", "command -v skwd-wall-v2 >/dev/null 2>&1 && exec skwd-wall-v2 || exec skwd-wall"])
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "wallpaperRandom"
        description: qsTr("Random wallpaper")
        onPressed: Launch.exec(["sh", "-c", "command -v skwd-wall-v2 >/dev/null 2>&1 && exec skwd-wall-v2 random || (command -v skwd-wall >/dev/null 2>&1 && exec skwd-wall random) || caelestia wallpaper -r"])
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "keybinds"
        description: qsTr("Open keybinds list")
        onPressed: Visibilities.toggleLauncher("keybinds")
    }
    CustomShortcut {
        name: "foot"
        description: qsTr("Launch Terminal")
        onPressed: Launch.exec([...GlobalConfig.general.apps.terminal])
    }
    CustomShortcut {
        name: "firefox"
        description: qsTr("Launch Browser")
        onPressed: {
            const browser = GlobalConfig.general.apps.browser;
            Launch.exec(browser.length > 0 ? [...browser] : ["firefox"]);
        }
    }
    CustomShortcut {
        name: "code"
        description: qsTr("Launch Editor")
        onPressed: Launch.exec(["code"])
    }
    CustomShortcut {
        name: "github-desktop"
        description: qsTr("Launch GitHub Desktop")
        onPressed: Launch.exec(["github-desktop"])
    }
    CustomShortcut {
        name: "nemo"
        description: qsTr("Launch File Manager")
        onPressed: Launch.exec(["nemo"])
    }
    CustomShortcut {
        name: "kcolorpicker"
        description: qsTr("Color Picker")
        onPressed: ColorPicker.pickColor()
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace1"
        description: qsTr("Switch to workspace 1")
        onPressed: Kwin.setDesktop(1)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace2"
        description: qsTr("Switch to workspace 2")
        onPressed: Kwin.setDesktop(2)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace3"
        description: qsTr("Switch to workspace 3")
        onPressed: Kwin.setDesktop(3)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace4"
        description: qsTr("Switch to workspace 4")
        onPressed: Kwin.setDesktop(4)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace5"
        description: qsTr("Switch to workspace 5")
        onPressed: Kwin.setDesktop(5)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace6"
        description: qsTr("Switch to workspace 6")
        onPressed: Kwin.setDesktop(6)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace7"
        description: qsTr("Switch to workspace 7")
        onPressed: Kwin.setDesktop(7)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace8"
        description: qsTr("Switch to workspace 8")
        onPressed: Kwin.setDesktop(8)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace9"
        description: qsTr("Switch to workspace 9")
        onPressed: Kwin.setDesktop(9)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "workspace10"
        description: qsTr("Switch to workspace 10")
        onPressed: Kwin.setDesktop(10)
    }
    ListModel {
        id: moveToWorkspaceModel
    }
    Instantiator {
        model: moveToWorkspaceModel

        // qmllint disable unresolved-type
        delegate: CustomShortcut {
            // qmllint enable unresolved-type
            required property int index
            readonly property int desktop: index + 1

            name: `moveToWorkspace${desktop}`
            description: qsTr("Move window to workspace %1").arg(desktop)
            // Like the switch shortcuts: the digit row runs out at 10, which is Meta+Shift+0.
            key: desktop <= 10 ? "Meta+Shift+" + desktop % 10 : ""
            onPressed: {
                const address = Kwin.activeWindow?.address;
                if (address)
                    Kwin.setWindowDesktop(address, desktop);
            }
        }
    }
    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                Visibilities.setDrawer(drawer, !Visibilities.drawerOpen(drawer));
                Logger.mark(`drawer=${drawer} toggled`);
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }
        function toggleTab(drawer: string, tab: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                if (drawer === "sidebar" && tab !== "") {
                    Visibilities.initialSidebarTab = tab;
                    Visibilities.setDrawer("sidebar", true);
                    return;
                }
                Visibilities.setDrawer(drawer, !Visibilities.drawerOpen(drawer));
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }
        function list(): string {
            const visibilities = Visibilities.getForActive();
            return Object.keys(visibilities).filter(k => typeof visibilities[k] === "boolean").join("\n");
        }

        target: "drawers"
    }
    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }
        function openPage(pageKey: string, subPageKey: string): void {
            const hasSubPage = subPageKey !== "-1" && subPageKey !== "" && subPageKey !== undefined;
            const parsedPage = /^\d+$/.test(pageKey) ? parseInt(pageKey) : pageKey;
            WindowFactory.create(null, {
                initialPageIdx: parsedPage,
                initialSubPage: hasSubPage ? subPageKey : ""
            });
        }
        function close(): void {
            WindowFactory.close();
        }

        target: "nexus"
    }
    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }
        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }
        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }
        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }
    IpcHandler {
        function action(name: string): void {
            Visibilities.toggleLauncher(name);
        }

        target: "launcher"
    }
    Instantiator {
        model: root.plasmyrShortcuts

        // qmllint disable unresolved-type
        delegate: CustomShortcut {
            // qmllint enable unresolved-type
            required property var modelData

            name: modelData.name
            description: qsTr(modelData.description)
            key: Config.general.plasmyrEnabled ? modelData.key : ""
            onPressed: {
                if (Config.general.plasmyrEnabled)
                    Quickshell.execDetached(["qdbus6", "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component.invokeShortcut", modelData.action]);
            }
        }
    }
    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate1"
        description: qsTr("Open dock entry 1")
        key: ""
        onPressed: DockManager.activateIndex(0)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate2"
        description: qsTr("Open dock entry 2")
        key: ""
        onPressed: DockManager.activateIndex(1)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate3"
        description: qsTr("Open dock entry 3")
        key: ""
        onPressed: DockManager.activateIndex(2)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate4"
        description: qsTr("Open dock entry 4")
        key: ""
        onPressed: DockManager.activateIndex(3)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate5"
        description: qsTr("Open dock entry 5")
        key: ""
        onPressed: DockManager.activateIndex(4)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate6"
        description: qsTr("Open dock entry 6")
        key: ""
        onPressed: DockManager.activateIndex(5)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate7"
        description: qsTr("Open dock entry 7")
        key: ""
        onPressed: DockManager.activateIndex(6)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate8"
        description: qsTr("Open dock entry 8")
        key: ""
        onPressed: DockManager.activateIndex(7)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockActivate9"
        description: qsTr("Open dock entry 9")
        key: ""
        onPressed: DockManager.activateIndex(8)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow1"
        description: qsTr("Open new window of dock entry 1")
        key: "Meta+Ctrl+1"
        onPressed: DockManager.activateNewIndex(0)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow2"
        description: qsTr("Open new window of dock entry 2")
        key: "Meta+Ctrl+2"
        onPressed: DockManager.activateNewIndex(1)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow3"
        description: qsTr("Open new window of dock entry 3")
        key: "Meta+Ctrl+3"
        onPressed: DockManager.activateNewIndex(2)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow4"
        description: qsTr("Open new window of dock entry 4")
        key: "Meta+Ctrl+4"
        onPressed: DockManager.activateNewIndex(3)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow5"
        description: qsTr("Open new window of dock entry 5")
        key: "Meta+Ctrl+5"
        onPressed: DockManager.activateNewIndex(4)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow6"
        description: qsTr("Open new window of dock entry 6")
        key: "Meta+Ctrl+6"
        onPressed: DockManager.activateNewIndex(5)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow7"
        description: qsTr("Open new window of dock entry 7")
        key: "Meta+Ctrl+7"
        onPressed: DockManager.activateNewIndex(6)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow8"
        description: qsTr("Open new window of dock entry 8")
        key: "Meta+Ctrl+8"
        onPressed: DockManager.activateNewIndex(7)
    }
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dockNewWindow9"
        description: qsTr("Open new window of dock entry 9")
        key: "Meta+Ctrl+9"
        onPressed: DockManager.activateNewIndex(8)
    }
}
