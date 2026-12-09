pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.services
import qs.utils
import qs.modules.nexus

Singleton {
    id: root

    property var openWindow: null
    readonly property bool openWindowActive: root.openWindow !== null && root.openWindow.nexus.windowActive
    // The window in front when this one was opened, which gets the focus back on close.
    property string returnAddress: ""

    function isAppWindow(w: var): bool {
        return !!w?.address && !w.minimized && !(w.class ?? "").includes("quickshell");
    }

    function create(parent: Item, props: var): var {
        props = props || {};
        if (root.isAppWindow(Kwin.activeWindow))
            root.returnAddress = Kwin.activeWindow.address;
        if (root.openWindow) {
            const win = root.openWindow;
            if (props.initialPageIdx !== undefined) {
                const isKey = typeof props.initialPageIdx === "string";
                const pageIdx = isKey
                    ? PageRegistry.indexForKey(props.initialPageIdx)
                    : props.initialPageIdx;
                const subPage = props.initialSubPage || (isKey ? PageRegistry.defaultSubPageForKey(props.initialPageIdx) : "");
                win.nexus.nState.goToSubPage(pageIdx, String(subPage));
            }
            win.visible = true;
            Qt.callLater(win.raise);
            win.nexus.forceActiveFocus();
            Logger.mark("nexus=reused");
            return win;
        }
        const resolvedProps = Object.assign({}, props);
        if (typeof resolvedProps.initialPageIdx === "string") {
            const key = resolvedProps.initialPageIdx;
            resolvedProps.initialPageIdx = PageRegistry.indexForKey(key);
            if (!resolvedProps.initialSubPage)
                resolvedProps.initialSubPage = PageRegistry.defaultSubPageForKey(key);
        }

        const win = nexusComp.createObject(parent ?? dummy, resolvedProps);
        root.openWindow = win;
        if (win) {
            win.visible = true;
            Qt.callLater(win.raise);
        }
        Logger.mark("nexus=created");
        return win;
    }

    function close(): void {
        if (root.openWindow)
            root.openWindow.visible = false;
    }

    function goBack(): void {
        if (!root.openWindow)
            return;
        const state = root.openWindow.nexus.nState;
        if (state.subPageKeyStack.length > 0)
            state.closeSubPage();
    }

    QtObject {
        id: dummy
    }

    // With focus following the mouse, KWin hands the focus of a closed window to the
    // surface under the cursor, which is the shell's own layer, so nothing gets it.
    // The window there is given it instead, as when a drawer lets go of input.
    Timer {
        id: refocusTimer

        interval: 50
        onTriggered: {
            if (root.openWindow?.visible || Kwin.pendingFocusAddress)
                return;
            if (Kwin.focusWindowUnderCursor())
                return;
            // Nothing under the cursor: the window that was in front gets it. The
            // active window may still read as this one for a moment, so it is not trusted.
            if (root.isAppWindow(Kwin.activeWindow))
                return;
            const back = (Kwin.windowList || []).find(w => w.address === root.returnAddress);
            const win = root.isAppWindow(back) ? back : Kwin.openedApp(Screens.activeScreen?.name ?? "");
            if (root.isAppWindow(win))
                Kwin.focusWindow(win.address);
        }
    }

    // building the window costs seconds of CPU, so it is built once while idle and then only hidden/shown
    Timer {
        running: true
        interval: 8000
        onTriggered: {
            if (root.openWindow)
                return;
            root.openWindow = nexusComp.createObject(dummy, {
                visible: false
            });
            Logger.mark("nexus=created");
        }
    }

    Component {
        id: nexusComp

        FloatingWindow {
            id: win

            property alias nexus: nexus
            property int initialPageIdx: 0
            property string initialSubPage: ""

            function raise(): void {
                const pageTitles = PageRegistry.pages.map(p => p.label);
                const target = Kwin.windowList.find(w => w.title === win.title || (pageTitles.includes(w.title) && w.class && w.class.includes("quickshell")));
                if (target?.address)
                    Kwin.focusWindow(target.address);
            }

            visible: true

            onVisibleChanged: {
                if (!visible)
                    refocusTimer.restart();
            }

            onClosed: {
                refocusTimer.restart();
                if (root.openWindow === win)
                    root.openWindow = null;
                win.destroy();
            }

            Component.onDestruction: {
                Logger.mark("nexus=destroyed");
                if (root.openWindow === win)
                    root.openWindow = null;
            }

            color: Colours.tPalette.m3surface
            // Commented because nexus bg depends on the above
            // color: GlobalConfig.appearance.transparency.enabled ? Qt.alpha(Colours.tPalette.m3surface, 0) : Colours.tPalette.m3surface

            surfaceFormat.opaque: false

            BackgroundEffect.blurRegion: Region {
                Region { x: -10; y: -10; width: 1; height: 1 }
                Region { item: (GlobalConfig.appearance.transparency.enabled && GlobalConfig.appearance.blur) ? nexus : null }
            }

            implicitWidth: nexus.implicitWidth
            implicitHeight: nexus.implicitHeight

            minimumSize.width: Math.max(1050, Tokens.sizes.nexus.minWidth)
            minimumSize.height: Tokens.sizes.nexus.minHeight

            contentItem.Config.screen: screen ? screen.name : (Screens.activeScreen?.name ?? "")
            contentItem.Tokens.screen: screen ? screen.name : (Screens.activeScreen?.name ?? "")

            title: PageRegistry.pages[nexus.nState.currentPageIdx] ? PageRegistry.pages[nexus.nState.currentPageIdx].label : "Nexus"

            Nexus {
                id: nexus

                anchors.fill: parent
                initialPageIdx: win.initialPageIdx
                initialSubPage: win.initialSubPage
                nState.screen: win.screen ?? Screens.activeScreen ?? Quickshell.screens[0]
                nState.isWindow: true
                onClose: win.visible = false
            }

            Behavior on color {
                CAnim {}
            }
        }
    }
}
