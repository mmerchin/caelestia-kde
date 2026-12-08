#!/usr/bin/env python3
# Hardware Pulse - data collector for the HwPulse service. Prints one JSON line per call.
# Standard library only; reads /proc and /sys, works on any Linux distro.
#
# GPU POWER RULE: a sleeping (runtime-suspended) GPU is never touched. Only
# cached sysfs attributes are read for it (runtime_status, vendor/device ids),
# which do not wake the card. On laptops with runtime PM, nvidia-smi is run
# only while some process actually uses the GPU, and at most every
# NV_MIN_GAP seconds: newer NVIDIA drivers need ~10 s of uninterrupted idle
# before they let the card sleep, and every query restarts that timer.
import json
import os
import shutil
import subprocess
import sys
import time

NV_MIN_GAP = 12
# The driver lets go of an unused card within ~15 s. Awake for longer without a
# visible client means a process we cannot inspect (another user's, e.g. a
# system service) is using it.
NV_HIDDEN_AWAKE = 30
# A client guessed from that alone is queried this sparingly. At NV_MIN_GAP the
# queries themselves keep the card awake, which keeps the guess true and the
# card from ever sleeping; this leaves the driver its idle window, so a card
# nobody uses falls asleep and the guess resets.
NV_HIDDEN_GAP = 45
RUNTIME = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"

# Optional external GPU status file (key:value|key:value or SLEEP/VM_ACTIVE),
# for setups where a separate service owns the GPU queries.
EXT_GPU_STATUS = "/dev/shm/gpu_status"
EXT_GPU_HELD = "/dev/shm/gpu_status.held"
EXT_VM_TEMP = os.path.expanduser("~/.config/gpu_val.txt")
# Optional sensor file of a fan-control service (KEY=VALUE lines). If it holds
# AVG_CPU, that is the CPU temperature the user's fan curve is driven by, so
# show exactly that number.
EXT_SENSORS = "/dev/shm/omen_sensors"
# Optional guest RAM usage (bytes) written by a VM agent; used if fresh.
VM_RAM_FILE = os.path.expanduser("~/.config/vm_ram.txt")


def read(path, default=None):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def to_int(v, default=None):
    try:
        return int(float(str(v).strip()))
    except (TypeError, ValueError):
        return default


def load_state(key):
    try:
        with open(f"{RUNTIME}/hwpulse_{key}.json") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_state(key, state):
    path = f"{RUNTIME}/hwpulse_{key}.json"
    try:
        with open(path + ".tmp", "w") as f:
            json.dump(state, f)
        os.replace(path + ".tmp", path)
    except OSError:
        pass


# ── hwmon ────────────────────────────────────────────────────────────────
def hwmon_devices():
    devs = []
    base = "/sys/class/hwmon"
    try:
        entries = sorted(os.listdir(base), key=lambda s: to_int(s[5:], 0))
    except OSError:
        return devs
    for d in entries:
        p = f"{base}/{d}"
        devs.append({"path": p, "name": read(f"{p}/name", ""),
                     "dev": os.path.realpath(f"{p}/device") if os.path.exists(f"{p}/device") else ""})
    return devs


def hw_temps(dev):
    out = []
    try:
        files = os.listdir(dev["path"])
    except OSError:
        return out
    for f in files:
        if f.startswith("temp") and f.endswith("_input"):
            n = f[4:-6]
            v = to_int(read(f"{dev['path']}/{f}"))
            if v is None or v <= 0 or v > 150000:
                continue
            out.append({"idx": to_int(n, 0), "label": read(f"{dev['path']}/temp{n}_label", ""),
                        "temp": v / 1000.0})
    return sorted(out, key=lambda t: t["idx"])


CPU_SENSORS = ("coretemp", "k10temp", "zenpower", "cpu_thermal", "cpu-thermal", "soc_thermal")


def cpu_temp(devs, mode="median"):
    """Returns (typical, hotspot).

    "Package id 0" / Tctl is the hottest spot on the die: a single boosting
    core can pin it near TjMax while the rest of the chip sits 30-40 °C lower,
    and a few such cores also drag the mean up. The median of the per-core
    (Intel) or per-CCD (AMD) sensors is the typical core temperature; the
    hotspot is reported separately."""
    for d in devs:
        if d["name"] not in CPU_SENSORS:
            continue
        ts = hw_temps(d)
        if not ts:
            continue
        hot = max(t["temp"] for t in ts)
        if mode == "max":
            return hot, hot
        parts = sorted(t["temp"] for t in ts if t["label"].startswith(("Core ", "Tccd")))
        if parts:
            if mode == "mean":
                return sum(parts) / len(parts), hot
            n = len(parts)
            return (parts[n // 2] if n % 2 else (parts[n // 2 - 1] + parts[n // 2]) / 2), hot
        for want in ("Tdie", "Tctl", "Package id 0"):
            for t in ts:
                if t["label"] == want:
                    return t["temp"], hot
        return sum(t["temp"] for t in ts) / len(ts), hot
    # Last resort: x86_pkg_temp thermal zone
    for z in sorted(os.listdir("/sys/class/thermal")) if os.path.isdir("/sys/class/thermal") else []:
        if read(f"/sys/class/thermal/{z}/type") == "x86_pkg_temp":
            v = to_int(read(f"/sys/class/thermal/{z}/temp"))
            if v:
                return v / 1000, v / 1000
    return None, None


# Non-CPU/GPU temperatures, ordered by usefulness as a "system" reading.
SYS_SENSORS = [
    ("spd5118", "ram"), ("jc42", "ram"),
    ("nvme", "ssd"), ("drivetemp", "disk"),
    ("pch_", "pch"),
    ("acpitz", "acpi"),
]


# Many laptop BIOSes publish an ACPI thermal zone that is a fixed placeholder
# (HP: 27.8 °C forever). A zone whose reading has not moved for this long is
# treated as fake and hidden; the frozen value is remembered across reboots so
# it stays hidden from the first update, and shows again if it ever changes.
FROZEN_KINDS = {"acpi": 300}


def frozen_filter(out, state):
    if state is None:
        return out
    path = os.path.join(STATE_DIR, "frozen.json")
    try:
        with open(path) as f:
            known = json.load(f)
    except (OSError, ValueError):
        known = {}
    same = state.get("sensSame", {})
    now = time.time()
    keep, changed = [], False
    for s in out:
        k, raw = s["kind"], s.pop("raw")
        limit = FROZEN_KINDS.get(k)
        if limit is None:
            keep.append(s)
            continue
        prev = same.get(k)
        if not prev or prev[0] != raw:
            same[k] = prev = [raw, now]
        if k in known and known[k] != raw:
            del known[k]
            changed = True
        if k not in known and now - prev[1] >= limit:
            known[k] = raw
            changed = True
        if known.get(k) != raw:
            keep.append(s)
    state["sensSame"] = same
    if changed:
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            with open(path + ".tmp", "w") as f:
                json.dump(known, f)
            os.replace(path + ".tmp", path)
        except OSError:
            pass
    return keep


def system_temps(devs, state=None, use_external=False):
    out = []
    seen = {}
    # A helper service may read board/chipset thermistors from the embedded
    # controller (root only) and publish them; those beat the ACPI zone.
    ext = {}
    if use_external:
        for key, kind in (("PCH_T", "pch"), ("BOARD_T", "board")):
            v = ext_sensor(key)
            if v is not None and 0 < v < 125:
                ext[kind] = v
    for prefix, kind in SYS_SENSORS:
        if kind == "acpi" and "board" in ext:
            out.append({"kind": "board", "temp": ext["board"], "count": 1, "raw": ext["board"]})
            seen["board"] = True
            continue
        if kind == "pch" and "pch" in ext and not any(d["name"].startswith(prefix) for d in devs):
            out.append({"kind": "pch", "temp": ext["pch"], "count": 1, "raw": ext["pch"]})
            seen["pch"] = True
            continue
        vals = []
        for d in devs:
            if d["name"].startswith(prefix):
                ts = hw_temps(d)
                if ts:
                    # Composite / first sensor per device, hottest device wins
                    vals.append(ts[0]["temp"])
        if vals and kind not in seen:
            seen[kind] = True
            out.append({"kind": kind, "temp": round(max(vals)), "count": len(vals), "raw": max(vals)})
    return frozen_filter(out, state) if state is not None else [
        {k: v for k, v in s.items() if k != "raw"} for s in out]


def fans(devs):
    out = []
    for d in devs:
        try:
            files = sorted(os.listdir(d["path"]))
        except OSError:
            continue
        for f in files:
            if f.startswith("fan") and f.endswith("_input"):
                n = f[3:-6]
                rpm = to_int(read(f"{d['path']}/{f}"))
                if rpm is None:
                    continue
                mx = to_int(read(f"{d['path']}/fan{n}_max"))
                out.append({"label": read(f"{d['path']}/fan{n}_label", ""), "src": d["name"],
                            "rpm": rpm, "max": mx if mx and 1000 < mx <= 12000 else None})
    # acpi_fan usually mirrors a fan a real driver already reports
    if any(f["src"] != "acpi_fan" for f in out):
        out = [f for f in out if f["src"] != "acpi_fan"]
    for i, f in enumerate(out):
        f["label"] = f["label"] or f"Fan {i + 1}"
    return out


# ── CPU ──────────────────────────────────────────────────────────────────
def cpu_usage(state):
    rows = []
    for line in (read("/proc/stat", "") or "").splitlines():
        if not line.startswith("cpu"):
            break
        p = line.split()
        vals = [int(x) for x in p[1:9]]
        rows.append([sum(vals), vals[3] + vals[4]])
    prev = state.get("cpu")
    state["cpu"] = rows
    if not prev or len(prev) != len(rows):
        prev = [[0, 0]] * len(rows)
    usage = []
    for (t, i), (pt, pi) in zip(rows, prev):
        dt, di = t - pt, i - pi
        usage.append(round(100.0 * (dt - di) / dt, 1) if dt > 0 else 0.0)
    return (usage[0], usage[1:]) if usage else (None, [])


def cpu_freq():
    freqs = []
    base = "/sys/devices/system/cpu"
    for d in os.listdir(base):
        if d.startswith("cpu") and d[3:].isdigit():
            v = to_int(read(f"{base}/{d}/cpufreq/scaling_cur_freq"))
            if v:
                freqs.append(v)
    if not freqs:
        return None, None
    return round(sum(freqs) / len(freqs) / 1e6, 2), round(max(freqs) / 1e6, 2)


def cpu_name():
    for line in (read("/proc/cpuinfo", "") or "").splitlines():
        if line.startswith(("model name", "Model", "Hardware")):
            name = line.split(":", 1)[1].strip()
            for junk in ("(R)", "(TM)", "(tm)", "CPU ", "Processor", "Intel ", "AMD "):
                name = name.replace(junk, "")
            name = name.split("@")[0]
            return " ".join(name.split())
    return ""


# ── RAM ──────────────────────────────────────────────────────────────────
def qemu_rss():
    total = 0
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        comm = read(f"/proc/{pid}/comm", "")
        if comm and comm.startswith("qemu-system"):
            for line in (read(f"/proc/{pid}/status", "") or "").splitlines():
                if line.startswith("VmRSS:"):
                    total += to_int(line.split()[1], 0) * 1024
    return total


def ram_info():
    m = {}
    for line in (read("/proc/meminfo", "") or "").splitlines():
        k, _, v = line.partition(":")
        m[k] = to_int(v.split()[0] if v.split() else 0, 0) * 1024
    gb = 1024 ** 3
    total = m.get("MemTotal", 0)
    used = total - m.get("MemAvailable", m.get("MemFree", 0))
    r = {"total": round(total / gb, 2), "used": round(used / gb, 2),
         "cache": round((m.get("Cached", 0) + m.get("Buffers", 0) + m.get("SReclaimable", 0)) / gb, 2),
         "swapTotal": round(m.get("SwapTotal", 0) / gb, 2),
         "swapUsed": round((m.get("SwapTotal", 0) - m.get("SwapFree", 0)) / gb, 2),
         "vm": False, "host": None, "guest": None, "vmReserved": None}
    q = qemu_rss()
    if q:
        r["vm"] = True
        r["host"] = round(max(0, used - q) / gb, 2)
        r["vmReserved"] = round(q / gb, 2)
        try:
            if time.time() - os.path.getmtime(VM_RAM_FILE) < 5:
                g = to_int(read(VM_RAM_FILE))
                if g:
                    r["guest"] = round(g / gb, 2)
                    # Real usage = host processes + what the guest actually uses
                    r["used"] = round((max(0, used - q) + g) / gb, 2)
        except OSError:
            pass
    return r


# ── GPU ──────────────────────────────────────────────────────────────────
VENDORS = {"0x10de": "nvidia", "0x1002": "amd", "0x8086": "intel"}


def pci_name(vendor, device):
    v, d = vendor[2:].lower(), device[2:].lower()
    for path in ("/usr/share/hwdata/pci.ids", "/usr/share/misc/pci.ids", "/usr/share/pci.ids"):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                in_vendor = False
                for line in f:
                    if line.startswith("#") or not line.strip():
                        continue
                    if not line.startswith("\t"):
                        if in_vendor:
                            break
                        in_vendor = line.lower().startswith(v + " ")
                    elif in_vendor and not line.startswith("\t\t") and line[1:].lower().startswith(d + " "):
                        name = line[1:].split(" ", 1)[1].strip()
                        # "GB203M / GN22-X11 [GeForce RTX 5090 Max-Q / Mobile]" -> bracket part
                        if "[" in name and name.endswith("]"):
                            name = name[name.rindex("[") + 1:-1]
                        return name
        except OSError:
            continue
    return None


def list_gpus():
    gpus = []
    base = "/sys/bus/pci/devices"
    try:
        addrs = sorted(os.listdir(base))
    except OSError:
        return gpus
    for a in addrs:
        cls = read(f"{base}/{a}/class", "")
        if not cls.startswith("0x03"):
            continue
        vendor = read(f"{base}/{a}/vendor", "")
        kind = VENDORS.get(vendor)
        if not kind:
            continue
        drv = os.path.basename(os.path.realpath(f"{base}/{a}/driver")) if os.path.exists(f"{base}/{a}/driver") else ""
        gpus.append({"addr": a, "path": f"{base}/{a}", "vendor": kind, "driver": drv,
                     "device": read(f"{base}/{a}/device", ""), "vendorId": vendor,
                     "bootVga": read(f"{base}/{a}/boot_vga") == "1"})
    return gpus


def pick_gpu(gpus, prefer):
    if prefer:
        for g in gpus:
            if g["addr"] == prefer:
                return g
    # Discrete first: NVIDIA, then a non-boot AMD, then any AMD, then Intel
    for test in (lambda g: g["vendor"] == "nvidia",
                 lambda g: g["vendor"] == "amd" and not g["bootVga"],
                 lambda g: g["vendor"] == "amd",
                 lambda g: True):
        for g in gpus:
            if test(g):
                return g
    return None


def is_suspended(path):
    rs = read(f"{path}/power/runtime_status", "")
    ps = read(f"{path}/power_state")
    return rs in ("suspended", "suspending") or (ps is not None and ps != "D0")


def drm_card(path):
    try:
        for c in os.listdir(f"{path}/drm"):
            if c.startswith("card"):
                return f"{path}/drm/{c}"
    except OSError:
        pass
    return None


def nvidia_clients():
    # Any other process holding a /dev/nvidia* node open? (/proc scan only; it
    # never opens the device itself, so it cannot wake or hold the card.)
    # Returns True, False, or None when nothing visible holds it but other
    # users' processes could not be inspected.
    me = str(os.getpid())
    hidden = False
    for pid in os.listdir("/proc"):
        if not pid.isdigit() or pid == me:
            continue
        try:
            fds = os.listdir(f"/proc/{pid}/fd")
        except PermissionError:
            hidden = True
            continue
        except OSError:
            continue
        for fd in fds:
            try:
                if os.readlink(f"/proc/{pid}/fd/{fd}").startswith("/dev/nvidia"):
                    if read(f"/proc/{pid}/comm", "") != "nvidia-persiste":
                        return True
            except OSError:
                continue
    return None if hidden else False


def awake_for(path, state):
    # Seconds the device has been continuously out of runtime suspend.
    st = read(f"{path}/power/runtime_suspended_time")
    now = time.time()
    prev = state.get("nvAwake")
    if not prev or prev[0] != st:
        state["nvAwake"] = prev = [st, now]
    return now - prev[1]


def nvidia_query(addr):
    exe = shutil.which("nvidia-smi")
    if not exe:
        return None
    bus = addr if addr.count(":") == 2 else "0000:" + addr
    try:
        out = subprocess.run(
            [exe, "-i", bus.upper(), "--query-gpu=temperature.gpu,power.draw,utilization.gpu,memory.used,memory.total",
             "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=3).stdout.strip().splitlines()
    except (OSError, subprocess.SubprocessError):
        return None
    if not out:
        return None
    p = [x.strip() for x in out[0].split(",")]
    if len(p) < 5:
        return None
    return {"temp": to_int(p[0]), "watt": to_int(p[1]), "util": to_int(p[2]),
            "vram": to_int(p[3]), "vramTotal": to_int(p[4])}


def ext_sensor(key):
    try:
        if time.time() - os.path.getmtime(EXT_SENSORS) > 10:
            return None
    except OSError:
        return None
    for line in (read(EXT_SENSORS, "") or "").splitlines():
        k, _, v = line.partition("=")
        if k.strip() == key:
            return to_int(v)
    return None


# ── Power ────────────────────────────────────────────────────────────────
def rapl_watts(state):
    # Package energy counter; root-only on most kernels since CVE-2020-8694,
    # in which case None is returned (never sudo).
    base = "/sys/class/powercap/intel-rapl:0"
    try:
        with open(f"{base}/energy_uj") as f:
            e = int(f.read())
    except (OSError, ValueError):
        return None
    now = time.time()
    prev = state.get("rapl")
    state["rapl"] = [e, now]
    if not prev or now - prev[1] <= 0:
        return None
    de = e - prev[0]
    if de < 0:
        de += to_int(read(f"{base}/max_energy_range_uj"), 0)
    return round(de / 1e6 / (now - prev[1]))


STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "hwpulse")


def load_calibration():
    try:
        with open(os.path.join(STATE_DIR, "calibration.json")) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_calibration(cal):
    try:
        os.makedirs(STATE_DIR, exist_ok=True)
        path = os.path.join(STATE_DIR, "calibration.json")
        with open(path + ".tmp", "w") as f:
            json.dump(cal, f)
        os.replace(path + ".tmp", path)
    except OSError:
        pass


# ── Rest-of-system model ─────────────────────────────────────────────────
# No laptop exposes its wall-socket power, but the parts that change it can be
# read live. rest = base + kd*brightness + kf*fan_load + kk*keyboard_light;
# the coefficients start from typical values and are fitted (recursive least
# squares) whenever the whole-system power is measured: on battery or USB-C.
PRIOR = [10.0, 6.0, 5.0, 3.0]          # W: base, full screen, fans at max, full keyboard light
PRIOR_VAR = [100.0, 25.0, 25.0, 9.0]
NOISE_VAR = 9.0


def backlight_level():
    base = "/sys/class/backlight"
    try:
        names = sorted(os.listdir(base))
    except OSError:
        return None
    # The panel's own controller, not a mirror exposed by a discrete GPU driver
    names.sort(key=lambda n: (n.startswith(("nvidia", "amdgpu_bl", "radeon")), n))
    for n in names:
        cur = to_int(read(f"{base}/{n}/actual_brightness")) or to_int(read(f"{base}/{n}/brightness"))
        mx = to_int(read(f"{base}/{n}/max_brightness"))
        if cur is not None and mx:
            return max(0.0, min(1.0, cur / mx))
    return None


def keyboard_light_level():
    # Generic LED class first, then the OmenRGB service if it runs here.
    try:
        for n in os.listdir("/sys/class/leds"):
            if "kbd_backlight" in n:
                cur = to_int(read(f"/sys/class/leds/{n}/brightness"))
                mx = to_int(read(f"/sys/class/leds/{n}/max_brightness"))
                if cur is not None and mx:
                    return cur / mx
    except OSError:
        pass
    sock_path = "/run/omenrgb/omenrgb.sock"
    if os.path.exists(sock_path):
        import socket
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sk:
                sk.settimeout(0.3)
                sk.connect(sock_path)
                sk.sendall(b'{"id":1,"cmd":"status","args":{}}\n')
                buf = b""
                while b"\n" not in buf:
                    chunk = sk.recv(65536)
                    if not chunk:
                        break
                    buf += chunk
            st = json.loads(buf.split(b"\n", 1)[0]).get("result") or {}
            if not st.get("keyboard"):
                return None
            return float(st.get("brightness_factor") or 0) if st.get("enabled") else 0.0
        except (OSError, ValueError):
            return None
    return None


def fan_load(fans, state):
    # Fan power grows roughly with the cube of speed.
    if not fans:
        return 0.0
    seen = max([state.get("fanSeen", 0)] + [f["rpm"] or 0 for f in fans])
    state["fanSeen"] = seen
    total = 0.0
    for f in fans:
        mx = f.get("max") or max(5000, seen)
        total += min(1.0, (f["rpm"] or 0) / mx) ** 3
    return round(total, 4)


def usbc_output():
    """Devices this machine powers over USB-C: (watts, count). The negotiated
    contract is the most the device may draw; USB-A ports report nothing."""
    base = "/sys/class/typec"
    watts, count = 0.0, 0
    try:
        ports = [p for p in os.listdir(base) if p.startswith("port") and "-" not in p]
    except OSError:
        return 0.0, 0
    for port in ports:
        if "[source]" not in (read(f"{base}/{port}/power_role", "") or ""):
            continue
        if not os.path.isdir(f"{base}/{port}-partner"):
            continue
        mode = read(f"{base}/{port}/power_operation_mode", "")
        w = {"3.0A": 15.0, "1.5A": 7.5, "default": 4.5}.get(mode)
        if mode == "usb_power_delivery":
            w = 0.0
            caps = f"{base}/{port}-partner/usb_power_delivery"
            try:
                for pd in os.listdir(caps):
                    sc = f"{caps}/{pd}/sink-capabilities"
                    for pdo in os.listdir(sc):
                        v = to_int(read(f"{sc}/{pdo}/voltage"))          # mV
                        i = to_int(read(f"{sc}/{pdo}/operational_current"))  # mA
                        if v and i:
                            w = max(w, v * i / 1e6)
            except OSError:
                pass
            w = w or 15.0
        if w:
            watts += w
            count += 1
    return round(watts, 1), count


def load_model():
    cal = load_calibration()
    m = cal.get("model")
    if not m:
        theta = list(PRIOR)
        n = 0
        if cal.get("samples", 0) >= 5:       # earlier single-number calibration
            theta[0] = max(3.0, cal["restW"] - PRIOR[1] - 0.5)
            n = cal["samples"]
        m = {"theta": theta, "P": [[PRIOR_VAR[i] if i == j else 0.0 for j in range(4)] for i in range(4)], "n": n}
    return cal, m


def learn_model(x, y):
    if not 0 <= y <= 200:
        return
    cal, m = load_model()
    th, P = m["theta"], m["P"]
    Px = [sum(P[i][j] * x[j] for j in range(4)) for i in range(4)]
    denom = NOISE_VAR + sum(x[i] * Px[i] for i in range(4))
    k = [v / denom for v in Px]
    err = y - sum(th[i] * x[i] for i in range(4))
    th = [max(0.0, th[i] + k[i] * err) for i in range(4)]
    P = [[P[i][j] - k[i] * Px[j] for j in range(4)] for i in range(4)]
    m.update(theta=th, P=P, n=m.get("n", 0) + 1)
    cal["model"] = m
    cal["updated"] = int(time.time())
    save_calibration(cal)


def usb_input_watts(ps, names):
    # USB-C PD charging: the port reports the negotiated input power.
    total = 0.0
    for n in names:
        if read(f"{ps}/{n}/type", "") != "USB" or read(f"{ps}/{n}/online") != "1":
            continue
        c, v = to_int(read(f"{ps}/{n}/current_now")), to_int(read(f"{ps}/{n}/voltage_now"))
        if c and v:
            total += abs(c) * v / 1e12
    return round(total, 1) if total > 1 else None


def power_info(state, gpu, use_external, base_w, fans_now=()):
    """base_w < 0: learn the rest-of-system draw automatically."""
    ps = "/sys/class/power_supply"
    ac, bat = None, None
    try:
        names = sorted(os.listdir(ps))
    except OSError:
        names = []
    for n in names:
        t = read(f"{ps}/{n}/type", "")
        if t == "Mains" and ac is None:
            ac = read(f"{ps}/{n}/online") == "1"
        elif t == "Battery" and bat is None and read(f"{ps}/{n}/scope", "System") != "Device":
            bat = f"{ps}/{n}"
    p = {"ac": ac, "battery": bat is not None, "batStatus": None, "batPercent": None,
         "batW": None, "cpu": None, "gpu": None, "charge": 0, "base": None, "baseSource": None,
         "calSamples": 0, "total": None, "totalKind": None, "cpuSource": None}
    if bat:
        p["batStatus"] = read(f"{bat}/status")
        p["batPercent"] = to_int(read(f"{bat}/capacity"))
        pw = to_int(read(f"{bat}/power_now"))
        if pw is None:
            c, v = to_int(read(f"{bat}/current_now")), to_int(read(f"{bat}/voltage_now"))
            pw = abs(c) * v / 1e6 if c is not None and v else None
        p["batW"] = round(pw / 1e6, 1) if pw is not None else None
        if ac is None:
            ac = p["batStatus"] != "Discharging"
            p["ac"] = ac

    cpu_w = rapl_watts(state)
    if cpu_w is not None:
        p["cpuSource"] = "rapl"
    elif use_external:
        cpu_w = ext_sensor("CPU_WATT")
        if cpu_w is not None:
            p["cpuSource"] = "external"
    p["cpu"] = cpu_w
    st = gpu.get("state")
    p["gpu"] = 0 if st == "sleep" else gpu.get("watt")
    if p["batStatus"] == "Charging" and p["batW"]:
        p["charge"] = p["batW"]

    # GPU share is known exactly only when it sleeps or was just queried
    gpu_known = st in ("sleep", "none") or (st == "active" and p["gpu"] is not None)
    measured, kind = None, None
    if p["batStatus"] == "Discharging" and p["batW"]:
        measured, kind = p["batW"], "battery"      # discharge rate = whole system
    else:
        usb = usb_input_watts(ps, names)
        if usb:
            measured, kind = usb, "usbc"           # PD input power = whole system

    # Live inputs of the rest-of-system model
    bright = backlight_level()
    kbd = keyboard_light_level()
    fl = fan_load(fans_now, state)
    usb_w, usb_n = usbc_output()
    x = [1.0, bright if bright is not None else 0.5, fl, kbd or 0.0]
    p["inputs"] = {"brightness": bright, "keyboard": kbd, "fanLoad": fl, "usbDevices": usb_n}
    p["usb"] = usb_w

    # Learn whenever the whole system is measured (USB devices excluded: only
    # their upper limit is known).
    if measured is not None and cpu_w is not None and gpu_known and usb_n == 0:
        learn_model(x, measured - cpu_w - (p["gpu"] or 0) - (p["charge"] if kind == "usbc" else 0))

    cal, m = load_model()
    th = m["theta"]
    if base_w >= 0:
        parts = {"base": base_w}
        p["baseSource"] = "manual"
    else:
        parts = {"base": th[0], "display": th[1] * x[1], "fans": th[2] * x[2],
                 "keyboard": th[3] * x[3] if kbd is not None else None}
        p["baseSource"] = "learned" if m.get("n", 0) >= 20 else "default"
    parts["usb"] = usb_w
    p["parts"] = {k: (round(v, 1) if v is not None else None) for k, v in parts.items()}
    p["base"] = round(sum(v for v in parts.values() if v))
    p["calSamples"] = m.get("n", 0)
    p["model"] = {"base": round(th[0], 1), "screen": round(th[1], 1), "fans": round(th[2], 1), "keyboard": round(th[3], 1)}
    p["calUpdated"] = cal.get("updated")

    if measured is not None:
        p["total"], p["totalKind"] = round(measured), kind
    elif cpu_w is not None:
        p["total"] = round(cpu_w + (p["gpu"] or 0) + p["charge"] + p["base"])
        p["totalKind"] = "estimate"
    return p


def gpu_external():
    raw = read(EXT_GPU_STATUS)
    if raw is None:
        return None
    g = {"state": "active"}
    try:
        g["age"] = round(time.time() - os.path.getmtime(EXT_GPU_STATUS))
    except OSError:
        pass
    if raw == "SLEEP":
        return {"state": "sleep", "age": g.get("age")}
    if raw == "VM_ACTIVE":
        g = {"state": "vm"}
        m = "".join(c for c in (read(EXT_VM_TEMP, "") or "") if c.isdigit())
        g["temp"] = to_int(m[:3]) if m else None
        return g
    if raw == "GPU_FIX":
        return {"state": "busy"}
    f = dict(p.split(":", 1) for p in raw.split("|") if ":" in p)
    g.update(temp=to_int(f.get("TEMP")), util=to_int(f.get("UTIL")), watt=to_int(f.get("WATT")),
             vram=to_int(f.get("VRAM")), vramTotal=to_int(f.get("VRAMT")))
    if os.path.exists(EXT_GPU_HELD):
        g["state"] = "idle"
        g["stale"] = True
    try:
        g["age"] = round(time.time() - os.path.getmtime(EXT_GPU_STATUS))
    except OSError:
        pass
    return g


def gpu_info(state, prefer, use_external):
    base = {"present": False, "vendor": None, "name": None, "state": "none",
            "temp": None, "util": None, "watt": None, "vram": None, "vramTotal": None,
            "utilKind": "load", "stale": False, "age": None}
    gpus = list_gpus()
    base["all"] = [{"addr": g["addr"], "vendor": g["vendor"]} for g in gpus]
    g = pick_gpu(gpus, prefer)
    if not g:
        return base
    names = state.setdefault("gpuNames", {})
    if g["addr"] not in names:
        names[g["addr"]] = pci_name(g["vendorId"], g["device"]) or g["vendor"].upper()
    base.update(present=True, vendor=g["vendor"], name=names[g["addr"]], addr=g["addr"])

    if g["vendor"] == "nvidia" and use_external:
        ext = gpu_external()
        # Ignore the helper's file when it is stale, or says "asleep" while the
        # card is plainly awake (e.g. it cannot see another user's process).
        if ext and ((ext.get("age") or 0) > 60
                    or (ext["state"] in ("sleep", "idle") and not is_suspended(g["path"]))):
            ext = None
        if ext:
            base.update(ext)
            base["source"] = "external"
            return base

    if g["driver"] in ("vfio-pci", "pci-stub"):
        base["state"] = "vm"
        return base
    if not g["driver"]:
        base["state"] = "nodriver"
        return base
    if is_suspended(g["path"]):
        base["state"] = "sleep"
        return base

    if g["vendor"] == "nvidia":
        cache = state.get("nv", {})
        runtime_pm = read(f"{g['path']}/power/control") == "auto"
        now = time.time()
        clients = nvidia_clients() if runtime_pm else True
        gap = NV_MIN_GAP
        if clients is None:
            clients = awake_for(g["path"], state) >= NV_HIDDEN_AWAKE
            gap = NV_HIDDEN_GAP
        if runtime_pm and not clients:
            # Nobody uses it: leave it alone so it can fall asleep.
            base.update({k: cache.get(k) for k in ("temp", "util", "watt", "vram", "vramTotal")})
            base["state"] = "idle"
            base["stale"] = True
            return base
        if not runtime_pm or now - cache.get("t", 0) >= gap:
            q = nvidia_query(g["addr"])
            if q:
                cache = dict(q, t=now)
                state["nv"] = cache
        base.update({k: cache.get(k) for k in ("temp", "util", "watt", "vram", "vramTotal")})
        base["age"] = round(now - cache["t"]) if "t" in cache else None
        base["state"] = "active" if "t" in cache else "nodata"
        return base

    card = drm_card(g["path"])
    hw = None
    try:
        for h in os.listdir(f"{g['path']}/hwmon"):
            hw = f"{g['path']}/hwmon/{h}"
    except OSError:
        pass
    if hw:
        t = to_int(read(f"{hw}/temp1_input"))
        base["temp"] = round(t / 1000) if t else None
        pw = to_int(read(f"{hw}/power1_average")) or to_int(read(f"{hw}/power1_input"))
        base["watt"] = round(pw / 1e6) if pw else None

    if g["vendor"] == "amd":
        base["util"] = to_int(read(f"{g['path']}/gpu_busy_percent"))
        vu, vt = to_int(read(f"{g['path']}/mem_info_vram_used")), to_int(read(f"{g['path']}/mem_info_vram_total"))
        if vu is not None and vt:
            base["vram"], base["vramTotal"] = round(vu / 2**20), round(vt / 2**20)
    elif g["vendor"] == "intel" and card:
        # No unprivileged busy counter on Intel; show clock vs. max as a proxy.
        act = to_int(read(f"{card}/gt_act_freq_mhz"))
        mx = to_int(read(f"{card}/gt_max_freq_mhz")) or to_int(read(f"{card}/gt_RP0_freq_mhz"))
        if act is None:
            for gt in ("tile0/gt0/freq0",):
                act = to_int(read(f"{g['path']}/{gt}/act_freq"))
                mx = to_int(read(f"{g['path']}/{gt}/max_freq"))
        if act is not None and mx:
            base["util"] = round(100 * act / mx)
            base["utilKind"] = "clock"
            base["clock"] = act
    base["state"] = "active"
    return base


def safe(fn, default, *a):
    # One odd sensor on some machine must not blank the whole widget.
    try:
        return fn(*a)
    except Exception:
        return default


def main():
    args = sys.argv[1:]
    key = "".join(c for c in (args[0] if args else "0") if c.isalnum()) or "0"
    prefer = args[1] if len(args) > 1 and args[1] not in ("", "auto") else None
    use_external = not (len(args) > 2 and args[2] == "0")
    temp_mode = args[3] if len(args) > 3 and args[3] in ("median", "mean", "max") else "median"
    base_w = min(200, to_int(args[4], -1)) if len(args) > 4 else -1   # -1 = learn automatically

    state = load_state(key)
    devs = safe(hwmon_devices, [])
    usage, cores = safe(cpu_usage, (None, []), state)
    freq, freq_max = safe(cpu_freq, (None, None))
    if "cpuName" not in state:
        state["cpuName"] = safe(cpu_name, "")

    # ~10 s smoothing (at 2 s updates), like a fan controller's moving average.
    avg_t, hot_t = safe(cpu_temp, (None, None), devs, temp_mode)
    ema = state.get("cpuEma")
    if state.get("cpuMode") != temp_mode:
        ema = None
        state["cpuMode"] = temp_mode
    if avg_t is not None:
        ema = avg_t if ema is None else ema + 0.3 * (avg_t - ema)
        state["cpuEma"] = ema

    gpu = safe(gpu_info, {"present": False, "state": "none", "all": []}, state, prefer, use_external)
    fan_list = safe(fans, [], devs)
    cpu_t = round(ema) if ema is not None else None
    cpu_src = "hwmon"
    if use_external:
        ext_t = safe(ext_sensor, None, "AVG_CPU")
        if ext_t is not None:
            cpu_t, cpu_src = ext_t, "external"

    data = {
        "cpu": {"name": state["cpuName"], "usage": usage, "cores": cores,
                "temp": cpu_t, "tempSource": cpu_src,
                "hotTemp": round(hot_t) if hot_t is not None else None,
                "freq": freq, "freqMax": freq_max},
        "gpu": gpu,
        "ram": safe(ram_info, {"total": 0, "used": 0, "cache": 0, "swapTotal": 0, "swapUsed": 0, "vm": False}),
        "sensors": safe(system_temps, [], devs, state, use_external),
        "fans": fan_list,
        "power": safe(power_info, {"total": None}, state, gpu, use_external, base_w, fan_list),
        "profile": read("/sys/firmware/acpi/platform_profile"),
    }
    save_state(key, state)
    print(json.dumps(data, separators=(",", ":")))


if __name__ == "__main__":
    main()
