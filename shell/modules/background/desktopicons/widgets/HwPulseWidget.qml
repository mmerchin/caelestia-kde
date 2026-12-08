pragma ComponentBehavior: Bound

import ".."
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.hwpulse
import qs.services

// Hardware Pulse on the desktop. Small, it is a tile per reading (CPU, GPU,
// memory, case, fan, power) over its history graph; big enough for the cards,
// it is the full view, in two columns when wide and scrolling when it does
// not fit.
DesktopWidget {
    id: root

    readonly property bool full: root.width >= 420 && root.height >= 360
    readonly property var d: HwPulse.d
    readonly property var power: root.d ? root.d.power : null
    readonly property bool hasPower: root.power !== null && root.power !== undefined && HwPulse.has(root.power.total)

    // A maximized or fullscreen window hides the desktop, so the collector can rest.
    readonly property string screenName: root.controller?.screenData?.name ?? ""
    readonly property bool covered: root.screenName !== "" && Kwin.windowHidesDesktopWidgets(root.screenName, false)
    property bool polling: false

    function syncPolling(): void {
        const want = !root.covered;
        if (want === root.polling)
            return;
        HwPulse.users += want ? 1 : -1;
        root.polling = want;
    }

    function tempColor(t: var, crit: real): color {
        if (!HwPulse.has(t))
            return Colours.palette.m3onSurface;
        if (t >= crit)
            return Colours.palette.m3error;
        if (t >= crit - 10)
            return Colours.palette.m3tertiary;
        return Colours.palette.m3onSurface;
    }

    onCoveredChanged: root.syncPolling()
    Component.onCompleted: root.syncPolling()
    Component.onDestruction: {
        if (root.polling)
            HwPulse.users--;
    }

    // Full view. Each layout only exists while it is the one shown.
    Loader {
        anchors.fill: parent
        active: root.full

        sourceComponent: Flickable {
            id: flick

            // The view shrinks to fit the widget rather than being cut off. It is
            // laid out at the width it gets once scaled, so it still fills the
            // widget; below the smallest readable scale it scrolls instead.
            property real fit: 1
            readonly property real minFit: 0.6

            function refit(): void {
                const h = view.implicitHeight;
                if (h <= 0 || flick.height <= 0)
                    return;
                const next = Math.max(flick.minFit, Math.min(1, flick.height / h));
                // A new width can rewrap text and change the height again; small
                // differences are left alone so this settles instead of bouncing.
                if (Math.abs(next - flick.fit) > 0.005)
                    flick.fit = next;
            }

            clip: true
            contentWidth: width
            contentHeight: view.implicitHeight * fit
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height + 1

            onHeightChanged: Qt.callLater(flick.refit)
            onWidthChanged: Qt.callLater(flick.refit)

            HwPulseView {
                id: view

                width: flick.width / flick.fit
                columns: flick.width >= 640 ? 2 : 1
                scale: flick.fit
                transformOrigin: Item.TopLeft

                onImplicitHeightChanged: Qt.callLater(flick.refit)
            }
        }
    }

    // Small: one tile per reading.
    Loader {
        anchors.fill: parent
        active: !root.full

        sourceComponent: GridLayout {
            columns: Math.max(1, Math.floor(width / 96))
            rowSpacing: Tokens.spacing.small
            columnSpacing: Tokens.spacing.small

            Tile {
                caption: qsTr("CPU")
                accent: Colours.palette.m3primary
                primary: root.d ? HwPulse.fmt(root.d.cpu.temp, 0) + "°" : "—"
                primaryColor: root.d ? root.tempColor(root.d.cpu.temp, 85) : Colours.palette.m3onSurface
                secondary: root.d ? HwPulse.fmt(root.d.cpu.usage, 0) + "%" : ""
                values: HwPulse.hCpu
            }

            Tile {
                readonly property string st: HwPulse.gpuSt
                readonly property bool hasTemp: root.d !== null && HwPulse.has(root.d.gpu.temp)

                visible: !root.d || root.d.gpu.present
                caption: qsTr("GPU")
                accent: st === "vm" ? Colours.palette.m3tertiary : Colours.palette.m3secondary
                dim: !(st === "active" || st === "idle" || st === "vm")
                primary: !root.d ? "—" : hasTemp ? HwPulse.fmt(root.d.gpu.temp, 0) + "°" : HwPulse.gpuLive ? HwPulse.fmt(root.d.gpu.util, 0) + "%" : HwPulse.gpuStateLabel(st)
                primaryColor: !root.d || dim ? Colours.palette.m3onSurface : root.tempColor(root.d.gpu.temp, 85)
                secondary: HwPulse.gpuLive && hasTemp ? HwPulse.fmt(root.d.gpu.util, 0) + "%" : (st === "vm" ? qsTr("VM") : "")
                values: HwPulse.hGpu
            }

            Tile {
                caption: qsTr("RAM")
                accent: Colours.palette.m3tertiary
                primary: root.d ? HwPulse.fmt(root.d.ram.used, 1) + "G" : "—"
                secondary: root.d && root.d.ram.vm ? qsTr("VM") : ""
                secondaryColor: Colours.palette.m3tertiary
                values: HwPulse.hRam
            }

            Tile {
                visible: HwPulse.sys0 !== null
                caption: qsTr("CASE")
                accent: Colours.palette.m3primaryFixedDim
                primary: HwPulse.sys0 ? HwPulse.fmt(HwPulse.sys0.temp, 0) + "°" : "—"
                primaryColor: HwPulse.sys0 ? root.tempColor(HwPulse.sys0.temp, 70) : Colours.palette.m3onSurface
                values: HwPulse.hSys
            }

            Tile {
                visible: HwPulse.fan0 !== null
                caption: qsTr("FAN")
                accent: Colours.palette.m3secondaryFixedDim
                primary: HwPulse.fan0 ? HwPulse.fmt(HwPulse.fan0.rpm, 0) : "—"
                // Tinted when the fans disagree.
                primaryColor: root.d && root.d.fans.length > 1 && Math.abs(root.d.fans[0].rpm - root.d.fans[1].rpm) > 150 ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
                values: HwPulse.hFan
                maxValue: HwPulse.fanMax
            }

            Tile {
                visible: root.hasPower
                caption: qsTr("PWR")
                accent: Colours.palette.m3tertiaryFixedDim
                primary: root.hasPower ? (root.power.totalKind === "estimate" ? "≈" : "") + root.power.total + "W" : "—"
                // On battery the charge level sits next to the draw.
                secondary: root.hasPower && root.power.batStatus === "Discharging" && HwPulse.has(root.power.batPercent) ? root.power.batPercent + "%" : ""
                values: HwPulse.hPow
                maxValue: 0
            }
        }
    }

    // One reading: a caption over the value, with its history graph behind.
    component Tile: StyledRect {
        id: tile

        property string caption
        property color accent
        property string primary
        property color primaryColor: Colours.palette.m3onSurface
        property string secondary
        property color secondaryColor: Colours.palette.m3onSurfaceVariant
        property var values: []
        property real maxValue: 100
        property bool dim: false

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 0
        radius: Tokens.rounding.medium
        color: Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.5)
        clip: true

        Sparkline {
            anchors.fill: parent
            anchors.topMargin: parent.height * 0.45
            visible: !tile.dim
            values: tile.values
            maxValue: tile.maxValue
            lineColor: tile.accent
            fillOpacity: 0.3
            lineWidth: 1
            opacity: 0.5
        }

        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.medium
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.caption
                color: tile.accent
                font: Tokens.font.label.builders.small.weight(Font.Bold).letterSpacing(1).build()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: tile.primary
                    color: tile.primaryColor
                    opacity: tile.dim ? 0.55 : 1
                    font: Tokens.font.title.builders.medium.weight(Font.DemiBold).tabularFigures().build()
                }

                StyledText {
                    visible: tile.secondary.length > 0
                    text: tile.secondary
                    color: tile.secondaryColor
                    font: Tokens.font.body.builders.small.tabularFigures().build()
                }
            }
        }
    }
}
