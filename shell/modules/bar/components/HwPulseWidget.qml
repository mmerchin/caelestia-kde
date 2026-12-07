pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.hwpulse
import qs.services

// Hardware Pulse readouts: CPU, GPU, memory, case temperature, fan and power,
// each over a small history graph. Hovering opens the full view.
StyledRect {
    id: root

    required property var popouts

    readonly property bool isHorizontal: Config.bar.position === "top" || Config.bar.position === "bottom"
    readonly property var d: HwPulse.d
    readonly property var power: root.d ? root.d.power : null
    readonly property bool hasPower: root.power !== null && root.power !== undefined && HwPulse.has(root.power.total)

    function tempColor(t: var, crit: real): color {
        if (!HwPulse.has(t))
            return Colours.palette.m3onSurface;
        if (t >= crit)
            return Colours.palette.m3error;
        if (t >= crit - 10)
            return Colours.palette.m3tertiary;
        return Colours.palette.m3onSurface;
    }

    function handleHover(pos: real, isHorizontal: bool, popouts: var): void {
        const size = isHorizontal ? root.implicitWidth : root.implicitHeight;
        if (pos < 0 || pos > size) {
            popouts.hasCurrent = false;
            return;
        }
        popouts.currentName = "hwpulse";
        popouts.currentCenter = isHorizontal ? root.mapToItem(null, root.implicitWidth / 2, 0).x : (root.mapToItem(null, 0, root.implicitHeight / 2).y ?? 0);
        popouts.hasCurrent = true;
    }

    implicitWidth: root.isHorizontal ? chips.implicitWidth + Tokens.padding.small * 2 : Tokens.sizes.bar.innerWidth
    implicitHeight: root.isHorizontal ? Tokens.sizes.bar.innerWidth : chips.implicitHeight + Tokens.padding.small * 2

    color: "transparent"
    radius: Tokens.rounding.full
    visible: enabled

    Component.onCompleted: HwPulse.users++
    Component.onDestruction: HwPulse.users--

    GridLayout {
        id: chips

        anchors.centerIn: parent
        flow: root.isHorizontal ? GridLayout.LeftToRight : GridLayout.TopToBottom
        rows: root.isHorizontal ? 1 : -1
        columns: root.isHorizontal ? -1 : 1
        rowSpacing: Tokens.spacing.extraSmall
        columnSpacing: Tokens.spacing.small

        Chip {
            caption: qsTr("CPU")
            accent: Colours.palette.m3primary
            primary: root.d ? HwPulse.fmt(root.d.cpu.temp, 0) + "°" : "—"
            primaryColor: root.d ? root.tempColor(root.d.cpu.temp, 85) : Colours.palette.m3onSurface
            primaryWidest: "100°"
            secondary: root.d ? HwPulse.fmt(root.d.cpu.usage, 0) + "%" : ""
            secondaryWidest: "100%"
            values: HwPulse.hCpu
        }

        Chip {
            readonly property string st: HwPulse.gpuSt
            readonly property bool hasTemp: root.d !== null && HwPulse.has(root.d.gpu.temp)

            visible: !root.d || root.d.gpu.present
            caption: qsTr("GPU")
            accent: st === "vm" ? Colours.palette.m3tertiary : Colours.palette.m3secondary
            dim: !(st === "active" || st === "idle" || st === "vm")
            primary: !root.d ? "—" : hasTemp ? HwPulse.fmt(root.d.gpu.temp, 0) + "°" : HwPulse.gpuLive ? HwPulse.fmt(root.d.gpu.util, 0) + "%" : HwPulse.gpuStateLabel(st)
            primaryColor: !root.d || dim ? Colours.palette.m3onSurface : root.tempColor(root.d.gpu.temp, 85)
            primaryWidest: "100°"
            secondary: HwPulse.gpuLive && hasTemp ? HwPulse.fmt(root.d.gpu.util, 0) + "%" : (st === "vm" ? qsTr("VM") : "")
            secondaryWidest: "100%"
            values: HwPulse.hGpu
        }

        Chip {
            caption: qsTr("RAM")
            accent: Colours.palette.m3tertiary
            primary: root.d ? HwPulse.fmt(root.d.ram.used, 1) + "G" : "—"
            primaryWidest: root.d ? HwPulse.fmt(root.d.ram.total, 0).replace(/\d/g, "0") + ".0G" : "00.0G"
            secondary: root.d && root.d.ram.vm ? qsTr("VM") : ""
            secondaryWidest: secondary
            secondaryColor: Colours.palette.m3tertiary
            values: HwPulse.hRam
        }

        Chip {
            visible: HwPulse.sys0 !== null
            caption: qsTr("CASE")
            accent: Colours.palette.m3primaryFixedDim
            primary: HwPulse.sys0 ? HwPulse.fmt(HwPulse.sys0.temp, 0) + "°" : "—"
            primaryColor: HwPulse.sys0 ? root.tempColor(HwPulse.sys0.temp, 70) : Colours.palette.m3onSurface
            primaryWidest: "100°"
            values: HwPulse.hSys
        }

        Chip {
            visible: HwPulse.fan0 !== null
            caption: qsTr("FAN")
            accent: Colours.palette.m3secondaryFixedDim
            primary: HwPulse.fan0 ? HwPulse.fmt(HwPulse.fan0.rpm, 0) : "—"
            // Tinted when the fans disagree.
            primaryColor: root.d && root.d.fans.length > 1 && Math.abs(root.d.fans[0].rpm - root.d.fans[1].rpm) > 150 ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
            primaryWidest: "0000"
            values: HwPulse.hFan
            maxValue: HwPulse.fanMax
        }

        Chip {
            visible: root.hasPower
            caption: qsTr("PWR")
            accent: Colours.palette.m3tertiaryFixedDim
            primary: root.hasPower ? (root.power.totalKind === "estimate" ? "≈" : "") + root.power.total + "W" : "—"
            primaryWidest: "≈000W"
            // On battery the charge level sits next to the draw.
            secondary: root.hasPower && root.power.batStatus === "Discharging" && HwPulse.has(root.power.batPercent) ? root.power.batPercent + "%" : ""
            secondaryWidest: "100%"
            values: HwPulse.hPow
            maxValue: 0
        }
    }

    // One readout: a caption over the value(s), with the history graph behind.
    // Its width is set by the widest value it can show, so it never resizes
    // while the numbers change.
    component Chip: Item {
        id: chip

        property string caption
        property color accent
        property string primary
        property color primaryColor: Colours.palette.m3onSurface
        property string primaryWidest
        property string secondary
        property color secondaryColor: Colours.palette.m3onSurfaceVariant
        property string secondaryWidest
        property var values: []
        property real maxValue: 100
        property bool dim: false

        readonly property font primaryFont: Tokens.font.body.builders.medium.weight(Font.DemiBold).tabularFigures().build()
        readonly property font secondaryFont: Tokens.font.body.builders.small.tabularFigures().build()
        readonly property real valueWidth: Math.ceil(primaryMetrics.advanceWidth) + (root.isHorizontal && chip.secondaryWidest.length > 0 ? Tokens.spacing.extraSmall + Math.ceil(secondaryMetrics.advanceWidth) : 0)

        implicitWidth: Math.max(captionText.implicitWidth, chip.valueWidth) + Tokens.padding.small * 2
        implicitHeight: Math.min(Tokens.sizes.bar.innerWidth, column.implicitHeight + Tokens.padding.small)

        TextMetrics {
            id: primaryMetrics

            font: chip.primaryFont
            text: chip.primary.length > chip.primaryWidest.length ? chip.primary : chip.primaryWidest
        }

        TextMetrics {
            id: secondaryMetrics

            font: chip.secondaryFont
            text: chip.secondaryWidest
        }

        Sparkline {
            anchors.fill: parent
            anchors.topMargin: parent.height * 0.45
            visible: !chip.dim
            values: chip.values
            maxValue: chip.maxValue
            lineColor: chip.accent
            fillOpacity: 0.3
            lineWidth: 1
            opacity: 0.45
        }

        ColumnLayout {
            id: column

            anchors.centerIn: parent
            spacing: -3

            StyledText {
                id: captionText

                Layout.alignment: Qt.AlignHCenter
                text: chip.caption
                color: chip.accent
                font: Tokens.font.label.builders.small.weight(Font.Bold).letterSpacing(1).build()
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    horizontalAlignment: Text.AlignHCenter
                    Layout.preferredWidth: Math.ceil(primaryMetrics.advanceWidth)
                    text: chip.primary
                    color: chip.primaryColor
                    opacity: chip.dim ? 0.55 : 1
                    font: chip.primaryFont
                }

                StyledText {
                    visible: root.isHorizontal && chip.secondaryWidest.length > 0
                    Layout.preferredWidth: Math.ceil(secondaryMetrics.advanceWidth)
                    text: chip.secondary
                    color: chip.secondaryColor
                    font: chip.secondaryFont
                }
            }
        }
    }
}
