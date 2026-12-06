pragma Singleton

import QtQuick
import Quickshell
import qs.services

/// The desktop left last, for the shortcut that goes back to it. A desktop only
/// browsed to in the overview is not one the user worked on: while the overview is
/// open the history holds still, and what counts is the desktop it closes on.
Singleton {
    id: root

    property int current: 0
    property int previous: 0

    function toggle(): void {
        if (Visibilities.overviewOpen)
            return;

        const here = Kwin.activeWsId;
        const count = Kwin.workspaces.length;
        let target = root.previous;
        // With nothing to go back to yet, the first two desktops trade places.
        if (target < 1 || target === here || (count > 0 && target > count))
            target = here === 1 ? 2 : 1;
        if (count > 0 && target > count)
            return;

        Kwin.setDesktop(target);
    }

    function commit(): void {
        const now = Kwin.activeWsId;
        if (now < 1 || now === root.current)
            return;

        if (root.current > 0)
            root.previous = root.current;
        root.current = now;
    }

    Component.onCompleted: root.current = Kwin.activeWsId

    Connections {
        function onActiveWsIdChanged(): void {
            if (!Visibilities.overviewOpen)
                root.commit();
        }

        target: Kwin
    }

    Connections {
        function onOverviewOpenChanged(): void {
            if (!Visibilities.overviewOpen)
                root.commit();
        }

        target: Visibilities
    }
}
