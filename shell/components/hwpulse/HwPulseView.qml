pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// The full Hardware Pulse view: usage rings, history graphs, per-thread load,
// VRAM, swap, every temperature and fan sensor, and the power draw. Whoever
// shows it registers with HwPulse.users, so the collector only runs while the
// view is actually on screen.
ColumnLayout {
    id: root

    // Cards per row; the power card always takes a full row.
    property int columns: 2

    readonly property var d: HwPulse.d
    readonly property color cCpu: Colours.palette.m3primary
    readonly property color cGpu: Colours.palette.m3secondary
    readonly property color cRam: Colours.palette.m3tertiary
    readonly property color cSys: Colours.palette.m3primaryFixedDim
    readonly property color cFan: Colours.palette.m3secondaryFixedDim
    readonly property color cPow: Colours.palette.m3tertiaryFixedDim
    readonly property color cTemp: Colours.palette.m3error
    readonly property color cMuted: Colours.palette.m3outline
    readonly property string histLabel: qsTr("last %1 min").arg(HwPulse.historyMinutes)

    readonly property var power: root.d && root.d.power ? root.d.power : null
    readonly property bool powerAvailable: root.power !== null && (HwPulse.has(root.power.total) || root.power.battery === true)

    function tempColor(t: var, crit: real): color {
        if (!HwPulse.has(t))
            return Colours.palette.m3onSurface;
        if (t >= crit)
            return Colours.palette.m3error;
        if (t >= crit - 10)
            return Colours.palette.m3tertiary;
        return Colours.palette.m3onSurface;
    }

    function gb(v: var, dec: int): string {
        return qsTr("%1 GB").arg(HwPulse.fmt(v, dec));
    }

    function watts(v: var): string {
        return HwPulse.has(v) ? HwPulse.fmt(v, 0) + " W" : "—";
    }

    function profileLabel(p: string): string {
        switch (p) {
        case "performance":
            return qsTr("Performance");
        case "balanced":
        case "balanced-performance":
            return qsTr("Balanced");
        case "low-power":
            return qsTr("Power saver");
        case "quiet":
            return qsTr("Quiet");
        case "cool":
            return qsTr("Cool");
        default:
            return p;
        }
    }

    spacing: Tokens.spacing.medium

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.small
        Layout.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.small

        MaterialIcon {
            text: "monitor_heart"
            color: Colours.palette.m3primary
            fontStyle: Tokens.font.icon.medium
        }

        StyledText {
            Layout.fillWidth: true
            text: qsTr("Hardware Pulse")
            font: Tokens.font.title.medium
        }

        StyledText {
            visible: root.d !== null && !!root.d.profile
            text: root.d && root.d.profile ? qsTr("Power profile: %1").arg(root.profileLabel(root.d.profile)) : ""
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.columns
        columnSpacing: Tokens.spacing.medium
        rowSpacing: Tokens.spacing.medium
        uniformCellWidths: true

        // ── Processor ─────────────────────────────────────────────────
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: qsTr("Processor")
            subtitle: root.d ? root.d.cpu.name : ""
            accent: root.cCpu

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.large

                Ring {
                    percent: root.d ? root.d.cpu.usage : NaN
                    colour: root.cCpu
                    text: root.d ? HwPulse.fmt(root.d.cpu.usage, 0) + "%" : "—"
                    subText: qsTr("usage")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Stat {
                        label: qsTr("Temperature")
                        value: root.d && HwPulse.has(root.d.cpu.temp) ? HwPulse.fmt(root.d.cpu.temp, 0) + " °C" : "—"
                        valueColor: root.d ? root.tempColor(root.d.cpu.temp, 85) : Colours.palette.m3onSurface
                        hint: root.d && HwPulse.has(root.d.cpu.hotTemp) ? qsTr("hottest core %1°").arg(root.d.cpu.hotTemp) : ""
                    }

                    Stat {
                        label: qsTr("Clock (avg / max)")
                        value: root.d && HwPulse.has(root.d.cpu.freq) ? HwPulse.fmt(root.d.cpu.freq, 2) + " GHz" : "—"
                        hint: root.d && HwPulse.has(root.d.cpu.freqMax) ? HwPulse.fmt(root.d.cpu.freqMax, 2) : ""
                    }
                }
            }

            Chart {
                values: HwPulse.hCpu
                lineColor: root.cCpu
                values2: HwPulse.hCpuT
                color2: root.cTemp
                minValue2: 30
                maxValue2: 100
            }

            Legend {
                c1: root.cCpu
                t1: qsTr("Usage")
                c2: root.cTemp
                t2: qsTr("Temperature")
            }

            StyledText {
                text: qsTr("%1 threads").arg(cores.n)
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            Row {
                id: cores

                readonly property int n: root.d ? root.d.cpu.cores.length : 0

                Layout.fillWidth: true
                Layout.preferredHeight: 24
                spacing: n > 32 ? 1 : 2

                Repeater {
                    model: cores.n

                    StyledRect {
                        id: core

                        required property int index
                        readonly property real u: root.d && root.d.cpu.cores[index] !== undefined ? root.d.cpu.cores[index] : 0

                        width: (cores.width - (cores.n - 1) * cores.spacing) / Math.max(1, cores.n)
                        height: cores.height
                        radius: Math.min(3, width / 2)
                        color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)

                        StyledRect {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            radius: parent.radius
                            height: Math.max(1, parent.height * core.u / 100)
                            color: core.u >= 90 ? Colours.palette.m3error : root.cCpu
                            opacity: 0.35 + 0.65 * core.u / 100

                            Behavior on height {
                                Anim {}
                            }
                        }
                    }
                }
            }
        }

        // ── Graphics ──────────────────────────────────────────────────
        Card {
            id: gpuCard

            readonly property string st: HwPulse.gpuSt
            // HwPulse.gpuLive can turn true a moment before root.d follows HwPulse.d.
            readonly property bool live: root.d !== null && HwPulse.gpuLive
            readonly property bool clock: root.d !== null && root.d.gpu.utilKind === "clock"
            readonly property bool hasVram: live && HwPulse.has(root.d.gpu.vram) && root.d.gpu.vramTotal > 0

            Layout.fillWidth: true
            Layout.fillHeight: true
            title: qsTr("Graphics")
            subtitle: root.d && root.d.gpu.name ? root.d.gpu.name : ""
            accent: root.cGpu
            badge: root.d && root.d.gpu.present ? HwPulse.gpuStateLabel(st) : ""
            badgeColor: st === "active" ? Colours.palette.m3success : st === "vm" || st === "busy" ? Colours.palette.m3tertiary : root.cMuted

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.large

                Ring {
                    percent: gpuCard.live ? root.d.gpu.util : NaN
                    colour: root.cGpu
                    text: gpuCard.live ? HwPulse.fmt(root.d.gpu.util, 0) + "%" : gpuCard.st === "sleep" ? "zZ" : gpuCard.st === "vm" ? qsTr("VM") : "—"
                    subText: gpuCard.live ? (gpuCard.clock ? qsTr("clock") : qsTr("usage")) : HwPulse.gpuStateLabel(gpuCard.st).toLocaleLowerCase()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Stat {
                        label: qsTr("Temperature")
                        value: root.d && HwPulse.has(root.d.gpu.temp) ? HwPulse.fmt(root.d.gpu.temp, 0) + " °C" : "—"
                        valueColor: root.d ? root.tempColor(root.d.gpu.temp, 85) : Colours.palette.m3onSurface
                    }

                    Stat {
                        visible: !gpuCard.clock
                        label: qsTr("Power")
                        value: root.d ? root.watts(root.d.gpu.watt) : "—"
                    }

                    Stat {
                        visible: gpuCard.clock
                        label: qsTr("Clock")
                        value: root.d && HwPulse.has(root.d.gpu.clock) ? root.d.gpu.clock + " MHz" : "—"
                    }
                }
            }

            BarRow {
                visible: !gpuCard.clock
                label: qsTr("VRAM")
                value: gpuCard.hasVram ? root.d.gpu.vram : 0
                maxValue: gpuCard.hasVram ? root.d.gpu.vramTotal : 1
                color: root.cGpu
                valueText: gpuCard.hasVram ? qsTr("%1 / %2 GB").arg(HwPulse.fmt(root.d.gpu.vram / 1024, 1)).arg(HwPulse.fmt(root.d.gpu.vramTotal / 1024, 0)) : "—"
            }

            Chart {
                values: HwPulse.hGpu
                lineColor: root.cGpu
                values2: HwPulse.hGpuT
                color2: root.cTemp
                minValue2: 30
                maxValue2: 100
            }

            Legend {
                c1: root.cGpu
                t1: gpuCard.clock ? qsTr("Clock") : qsTr("Usage")
                c2: root.cTemp
                t2: qsTr("Temperature")
            }

            Hint {
                text: !root.d || !root.d.gpu.present ? qsTr("No GPU found.") : gpuCard.st === "sleep" ? qsTr("The GPU is powered down and is not queried, so it stays asleep.") : gpuCard.st === "idle" ? qsTr("No application is using the GPU; queries are paused so it can power down. Showing the last known values.") : gpuCard.st === "vm" ? qsTr("The GPU is passed through to a virtual machine.") : gpuCard.st === "nodriver" ? qsTr("No driver is bound to this GPU.") : gpuCard.st === "nodata" ? qsTr("No data yet (is nvidia-smi installed?).") : gpuCard.clock ? qsTr("Intel GPUs expose no unprivileged usage counter; the gauge shows the current clock relative to the maximum.") : root.d.gpu.vendor === "nvidia" && HwPulse.has(root.d.gpu.age) && root.d.gpu.age > 3 ? qsTr("Updated %1 s ago (queried sparingly to let the GPU sleep).").arg(root.d.gpu.age) : ""
            }
        }

        // ── Memory ────────────────────────────────────────────────────
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: qsTr("Memory")
            subtitle: root.d ? root.gb(root.d.ram.total, 0) : ""
            accent: root.cRam
            badge: root.d && root.d.ram.vm ? qsTr("VM running") : ""
            badgeColor: Colours.palette.m3tertiary

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.large

                Ring {
                    percent: root.d && root.d.ram.total > 0 ? 100 * root.d.ram.used / root.d.ram.total : NaN
                    colour: root.cRam
                    text: root.d && root.d.ram.total > 0 ? HwPulse.fmt(100 * root.d.ram.used / root.d.ram.total, 0) + "%" : "—"
                    subText: qsTr("used")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Stat {
                        label: qsTr("In use")
                        value: root.d ? root.gb(root.d.ram.used, 1) : "—"
                        hint: root.d ? "/ " + HwPulse.fmt(root.d.ram.total, 0) : ""
                    }

                    Stat {
                        label: qsTr("Cache")
                        value: root.d ? root.gb(root.d.ram.cache, 1) : "—"
                    }
                }
            }

            BarRow {
                visible: root.d !== null && root.d.ram.vm
                label: qsTr("Host")
                value: root.d && HwPulse.has(root.d.ram.host) ? root.d.ram.host : 0
                maxValue: root.d ? root.d.ram.total : 1
                color: root.cRam
                valueText: root.d && HwPulse.has(root.d.ram.host) ? root.gb(root.d.ram.host, 1) : ""
            }

            BarRow {
                visible: root.d !== null && root.d.ram.vm && HwPulse.has(root.d.ram.guest)
                label: qsTr("Guest")
                value: root.d && HwPulse.has(root.d.ram.guest) ? root.d.ram.guest : 0
                maxValue: root.d ? root.d.ram.total : 1
                color: Colours.palette.m3tertiary
                valueText: root.d && HwPulse.has(root.d.ram.guest) ? root.gb(root.d.ram.guest, 1) : ""
            }

            BarRow {
                visible: root.d !== null && root.d.ram.vm
                label: qsTr("VM reserved")
                value: root.d && HwPulse.has(root.d.ram.vmReserved) ? root.d.ram.vmReserved : 0
                maxValue: root.d ? root.d.ram.total : 1
                color: root.cMuted
                valueText: root.d && HwPulse.has(root.d.ram.vmReserved) ? root.gb(root.d.ram.vmReserved, 1) : ""
            }

            BarRow {
                visible: root.d !== null && root.d.ram.swapTotal > 0
                label: qsTr("Swap")
                value: root.d ? root.d.ram.swapUsed : 0
                maxValue: root.d && root.d.ram.swapTotal > 0 ? root.d.ram.swapTotal : 1
                color: Qt.darker(root.cRam, 1.4)
                valueText: root.d ? root.gb(root.d.ram.swapUsed, 1) : ""
            }

            Chart {
                values: HwPulse.hRam
                lineColor: root.cRam
            }

            Legend {
                c1: root.cRam
                t1: qsTr("Used %")
            }
        }

        // ── Thermals & fans ───────────────────────────────────────────
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: qsTr("Thermals & fans")
            accent: root.cFan

            BarRow {
                label: qsTr("CPU")
                value: root.d && HwPulse.has(root.d.cpu.temp) ? root.d.cpu.temp : NaN
                color: root.cCpu
                valueText: root.d && HwPulse.has(root.d.cpu.temp) ? HwPulse.fmt(root.d.cpu.temp, 0) + " °C" : "—"
                valueColor: root.d ? root.tempColor(root.d.cpu.temp, 85) : Colours.palette.m3onSurface
            }

            BarRow {
                visible: root.d !== null && root.d.gpu.present
                label: qsTr("GPU")
                value: root.d && HwPulse.has(root.d.gpu.temp) ? root.d.gpu.temp : NaN
                color: root.cGpu
                valueText: root.d && HwPulse.has(root.d.gpu.temp) ? HwPulse.fmt(root.d.gpu.temp, 0) + " °C" : HwPulse.gpuStateLabel(HwPulse.gpuSt)
                valueColor: root.d ? root.tempColor(root.d.gpu.temp, 85) : Colours.palette.m3onSurface
            }

            Repeater {
                // A count as the model keeps the delegates across updates, so the
                // bars glide to their new values instead of growing from zero.
                model: root.d ? root.d.sensors.length : 0

                BarRow {
                    required property int index
                    readonly property var sensor: root.d && root.d.sensors[index] ? root.d.sensors[index] : ({
                            kind: "",
                            temp: NaN
                        })
                    readonly property bool isCase: index === 0

                    label: isCase ? qsTr("Case (%1)").arg(HwPulse.sensorLabel(sensor.kind)) : HwPulse.sensorLabel(sensor.kind)
                    value: sensor.temp
                    color: isCase ? root.cSys : Qt.alpha(root.cSys, 0.6)
                    valueText: HwPulse.fmt(sensor.temp, 0) + " °C"
                    valueColor: root.tempColor(sensor.temp, 70)
                }
            }

            StyledRect {
                visible: root.d !== null && root.d.fans.length > 0
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.palette.m3outlineVariant
            }

            Repeater {
                model: root.d ? root.d.fans.length : 0

                BarRow {
                    required property int index
                    readonly property var fan: root.d && root.d.fans[index] ? root.d.fans[index] : ({
                            label: "",
                            rpm: NaN
                        })

                    label: fan.label
                    value: fan.rpm
                    maxValue: HwPulse.fanMax
                    color: root.cFan
                    valueText: HwPulse.fmt(fan.rpm, 0) + " rpm"
                }
            }

            Hint {
                text: root.d && root.d.fans.length === 0 ? qsTr("No fan sensors exposed by the kernel.") : ""
            }

            Chart {
                values: HwPulse.hFan
                lineColor: root.cFan
                maxValue: HwPulse.fanMax
                values2: HwPulse.hSys
                color2: root.cSys
                minValue2: 20
                maxValue2: 90
            }

            Legend {
                c1: root.cFan
                t1: HwPulse.fan0 ? HwPulse.fan0.label : qsTr("Fan")
                c2: root.cSys
                t2: HwPulse.sys0 ? qsTr("Case °C") : ""
            }
        }

        // ── Power ─────────────────────────────────────────────────────
        Card {
            id: powCard

            readonly property var p: root.power
            readonly property bool has: p !== null && HwPulse.has(p.total)
            readonly property bool onBattery: p !== null && p.batStatus === "Discharging"
            readonly property real scale: has ? Math.max(1, p.total) : 1
            // Per-part view only for the AC estimate with the learned model.
            readonly property bool split: has && p.totalKind === "estimate" && p.baseSource !== "manual" && p.parts !== undefined

            function part(k: string): real {
                return p && p.parts && HwPulse.has(p.parts[k]) ? p.parts[k] : 0;
            }

            visible: root.powerAvailable
            Layout.fillWidth: true
            Layout.columnSpan: root.columns
            title: qsTr("Power")
            subtitle: !p ? "" : p.ac ? qsTr("On AC power") : qsTr("On battery")
            accent: root.cPow
            badge: p && p.battery && HwPulse.has(p.batPercent) ? p.batPercent + "%" + (p.batStatus === "Charging" ? " ↑" : p.batStatus === "Discharging" ? " ↓" : "") : ""
            badgeColor: p && HwPulse.has(p.batPercent) && p.batPercent <= 15 && onBattery ? Colours.palette.m3error : root.cPow

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraLarge

                ColumnLayout {
                    Layout.preferredWidth: 200
                    Layout.alignment: Qt.AlignTop
                    spacing: 0

                    StyledText {
                        text: powCard.has ? (powCard.p.totalKind === "estimate" ? "≈ " : "") + powCard.p.total + " W" : "—"
                        font: Tokens.font.headline.builders.medium.tabularFigures().build()
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: !powCard.has ? qsTr("CPU power is not readable without root") : powCard.p.totalKind === "battery" ? qsTr("measured from battery discharge") : powCard.p.totalKind === "usbc" ? qsTr("measured at the USB-C input") : powCard.p.baseSource === "default" ? qsTr("estimate — run on battery for a few minutes to calibrate") : qsTr("estimated system draw")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.WordWrap
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    BarRow {
                        label: qsTr("CPU")
                        color: root.cCpu
                        value: powCard.p && HwPulse.has(powCard.p.cpu) ? powCard.p.cpu : 0
                        maxValue: powCard.scale
                        valueText: powCard.p ? root.watts(powCard.p.cpu) : "—"
                    }

                    BarRow {
                        visible: root.d !== null && root.d.gpu.present
                        label: qsTr("GPU")
                        color: root.cGpu
                        value: powCard.p && HwPulse.has(powCard.p.gpu) ? powCard.p.gpu : 0
                        maxValue: powCard.scale
                        valueText: powCard.p ? root.watts(powCard.p.gpu) : "—"
                    }

                    BarRow {
                        visible: powCard.p !== null && powCard.p.charge > 0
                        label: qsTr("Charging")
                        color: root.cPow
                        value: powCard.p ? powCard.p.charge : 0
                        maxValue: powCard.scale
                        valueText: powCard.p ? root.watts(powCard.p.charge) : "—"
                    }

                    // On AC: the rest of the system, part by part, from live readings
                    // (brightness, keyboard light, fans, USB-C devices) and the learned
                    // watts of each. On battery: the measured remainder.
                    BarRow {
                        readonly property var inp: powCard.p && powCard.p.inputs ? powCard.p.inputs : ({})

                        visible: powCard.split
                        label: HwPulse.has(inp.brightness) ? qsTr("Screen %1%").arg(Math.round(inp.brightness * 100)) : qsTr("Screen")
                        color: Colours.palette.m3primaryContainer
                        value: powCard.part("display")
                        maxValue: powCard.scale
                        valueText: root.watts(powCard.part("display"))
                    }

                    BarRow {
                        visible: powCard.split && HwPulse.has(powCard.p.parts.keyboard)
                        label: qsTr("Keyboard light")
                        color: Colours.palette.m3secondaryContainer
                        value: powCard.part("keyboard")
                        maxValue: powCard.scale
                        valueText: root.watts(powCard.part("keyboard"))
                    }

                    BarRow {
                        visible: powCard.split
                        label: qsTr("Fans")
                        color: root.cFan
                        value: powCard.part("fans")
                        maxValue: powCard.scale
                        valueText: root.watts(powCard.part("fans"))
                    }

                    BarRow {
                        visible: powCard.p !== null && (powCard.p.usb || 0) > 0
                        label: qsTr("USB devices (%1)").arg(powCard.p && powCard.p.inputs ? powCard.p.inputs.usbDevices : 0)
                        color: Colours.palette.m3tertiaryContainer
                        value: powCard.p ? powCard.p.usb || 0 : 0
                        maxValue: powCard.scale
                        valueText: powCard.p ? "≤ " + root.watts(powCard.p.usb) : "—"
                    }

                    BarRow {
                        readonly property real rest: !powCard.has ? 0 : powCard.p.totalKind !== "estimate" ? Math.max(0, powCard.p.total - (powCard.p.cpu || 0) - (powCard.p.gpu || 0)) : powCard.part("base")

                        visible: powCard.has
                        label: !powCard.p || powCard.p.totalKind !== "estimate" ? qsTr("Rest") : powCard.p.baseSource === "manual" ? qsTr("Rest (fixed)") : qsTr("Other")
                        color: root.cMuted
                        value: rest
                        maxValue: powCard.scale
                        valueText: root.watts(rest)
                    }
                }
            }

            Chart {
                values: HwPulse.hPow
                lineColor: root.cPow
                maxValue: 0
            }

            Legend {
                c1: root.cPow
                t1: qsTr("Total W")
            }
        }
    }

    // ── Building blocks ───────────────────────────────────────────────
    component Ring: CircularProgress {
        id: ring

        property real percent: NaN
        property color colour
        property string text
        property string subText

        implicitSize: 112
        startAngle: -225
        sweepAngle: 270
        fgColour: ring.colour
        bgColour: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
        value: isNaN(ring.percent) ? 0 : ring.percent / 100

        Behavior on clampedVal {
            Anim {}
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 0

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: ring.text
                color: ring.colour
                font: Tokens.font.title.builders.medium.tabularFigures().build()
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: ring.subText
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
    }

    component Stat: ColumnLayout {
        id: stat

        property string label
        property string value
        property color valueColor: Colours.palette.m3onSurface
        property string hint

        Layout.fillWidth: true
        spacing: 0

        StyledText {
            text: stat.label
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                text: stat.value
                color: stat.valueColor
                font: Tokens.font.title.builders.small.tabularFigures().build()
            }

            StyledText {
                Layout.fillWidth: true
                visible: stat.hint.length > 0
                elide: Text.ElideRight
                text: stat.hint
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
    }

    component Legend: RowLayout {
        id: legend

        property color c1
        property string t1
        property color c2
        property string t2

        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        StyledRect {
            implicitWidth: 10
            implicitHeight: 3
            radius: Tokens.rounding.full
            color: legend.c1
        }

        StyledText {
            text: legend.t1
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Row {
            visible: legend.t2.length > 0
            spacing: 2

            Rectangle {
                width: 4
                height: 2
                color: legend.c2
            }

            Rectangle {
                width: 4
                height: 2
                color: legend.c2
            }
        }

        StyledText {
            visible: legend.t2.length > 0
            text: legend.t2
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Item {
            Layout.fillWidth: true
        }

        StyledText {
            text: root.histLabel
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
        }
    }

    component Chart: Sparkline {
        Layout.fillWidth: true
        Layout.preferredHeight: 56
        grid: true
    }

    component Hint: StyledText {
        Layout.fillWidth: true
        visible: text.length > 0
        wrapMode: Text.WordWrap
        color: Colours.palette.m3outline
        font: Tokens.font.body.small
    }
}
