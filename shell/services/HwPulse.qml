pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/// Hardware Pulse: CPU, GPU, VRAM, memory, temperatures, fans and power draw
/// with a short history for the graphs.
///
/// The reading belongs to `scripts/hwpulse.py`, which never wakes a sleeping
/// GPU: a runtime-suspended card is only read from cached sysfs attributes,
/// and nvidia-smi runs only while another process holds the card open. The
/// script is polled only while something on screen shows the data; views
/// register themselves through `users`.
Singleton {
    id: root

    /// Number of views showing the data. Polling stops at zero.
    property int users: 0

    /// Latest sample from the script, or null before the first one.
    property var d: null

    readonly property int interval: 2000
    readonly property int historyMinutes: 3
    readonly property int histLen: Math.round(root.historyMinutes * 60000 / root.interval)

    // History arrays; a new array is assigned each time so graphs repaint.
    property var hCpu: []
    property var hCpuT: []
    property var hGpu: []
    property var hGpuT: []
    property var hRam: []
    property var hSys: []
    property var hFan: []
    property var hPow: []
    property int fanSeenMax: 0

    readonly property string gpuSt: root.d && root.d.gpu ? root.d.gpu.state : "none"
    readonly property bool gpuLive: (root.gpuSt === "active" || root.gpuSt === "idle") && root.d.gpu.util !== null && root.d.gpu.util !== undefined
    readonly property var sys0: root.d ? root.pickCase(root.d.sensors) : null
    readonly property var fan0: root.d && root.d.fans && root.d.fans.length ? root.d.fans[0] : null
    readonly property real fanMax: root.fan0 && root.fan0.max ? root.fan0.max : Math.max(5000, Math.ceil(root.fanSeenMax / 1000) * 1000)

    function gpuStateLabel(state: string): string {
        switch (state) {
        case "active":
            return qsTr("Active");
        case "idle":
            return qsTr("Idle");
        case "sleep":
            return qsTr("Asleep");
        case "vm":
            return qsTr("VM");
        case "busy":
            return qsTr("Busy");
        case "nodriver":
            return qsTr("No driver");
        case "nodata":
            return qsTr("No data");
        default:
            return qsTr("None");
        }
    }

    function sensorLabel(kind: string): string {
        switch (kind) {
        case "ram":
            return qsTr("Memory");
        case "ssd":
            return qsTr("NVMe SSD");
        case "disk":
            return qsTr("Disk");
        case "pch":
            return qsTr("Chipset");
        case "acpi":
        case "board":
            return qsTr("Motherboard");
        default:
            return kind;
        }
    }

    /// The case temperature: the first sensor, as the collector orders them
    /// memory > SSD > chipset > ACPI.
    function pickCase(sensors: var): var {
        return sensors && sensors.length ? sensors[0] : null;
    }

    function has(v: var): bool {
        return v !== null && v !== undefined && !(typeof v === "number" && isNaN(v));
    }

    function fmt(v: var, dec: int): string {
        if (!root.has(v))
            return "—";
        return Number(v).toLocaleString(Qt.locale(), "f", dec);
    }

    function push(arr: var, v: var): var {
        const a = arr.slice();
        a.push(root.has(v) ? v : NaN);
        while (a.length > root.histLen)
            a.shift();
        return a;
    }

    function take(j: var): void {
        root.d = j;
        const st = j.gpu.state;
        const live = st === "active" || st === "idle";
        root.hCpu = root.push(root.hCpu, j.cpu.usage);
        root.hCpuT = root.push(root.hCpuT, j.cpu.temp);
        root.hGpu = root.push(root.hGpu, live ? j.gpu.util : (st === "sleep" ? 0 : NaN));
        root.hGpuT = root.push(root.hGpuT, (live || st === "vm") ? j.gpu.temp : NaN);
        root.hRam = root.push(root.hRam, j.ram.total > 0 ? 100 * j.ram.used / j.ram.total : NaN);
        const cs = root.pickCase(j.sensors);
        root.hSys = root.push(root.hSys, cs ? cs.temp : NaN);
        root.hFan = root.push(root.hFan, j.fans.length ? j.fans[0].rpm : NaN);
        root.hPow = root.push(root.hPow, j.power ? j.power.total : NaN);
        for (const fan of j.fans)
            if (fan.rpm > root.fanSeenMax)
                root.fanSeenMax = fan.rpm;
    }

    Timer {
        interval: root.interval
        running: root.users > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!collector.running)
                collector.running = true;
        }
    }

    Process {
        id: collector

        // "shell" keys the collector's state file, apart from the widget's.
        command: ["python3", "-I", Quickshell.shellPath("scripts/hwpulse.py"), "shell", "auto", "1", "median", "-1"]

        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (out === "")
                    return;
                try {
                    root.take(JSON.parse(out));
                } catch (e) {
                    // A torn sample is dropped; the next one follows in a moment.
                }
            }
        }
    }
}
