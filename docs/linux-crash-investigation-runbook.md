# Desktop Crash Investigation & Hardware Runbook

> **Inspected:** 2026-12-13  
> **Host:** ASRock Z170 Pro4S / Intel Core i5-6600K / Ubuntu 20.04.4 LTS

---

## TL;DR — Assessment & Best Guess

- **Primary suspect (~75%): Aging / failing power supply (PSU).**
- **Secondary suspect (~25%): Aging motherboard (VRM/capacitors) or a flaky case reset switch.**
- **Ruled out:** OS/kernel/drivers, CPU overheating, storage (SSD/HDD), CMOS battery, and the discrete GPU alone.
- **Open physical mystery:** The **AMD Radeon RX 480/580** stopped appearing on the PCIe bus on **Dec 14, 2025** and is currently not detected at all. Confirm physically whether it is still plugged in and powered.

**Why it points to power delivery:**
- **27+ sudden hard power-cuts** between June 2025 and Jan 2026 with **zero** kernel panics, MCEs, memory errors, disk I/O errors, or overheating warnings.
- Archived logs contain thousands of raw `NULL` bytes (ext4 evidence of power vanishing mid-write) and the WD HDD logged **48 emergency power-off head retracts**.
- Hard crashes **kept happening even after the AMD GPU vanished** (running on Intel integrated graphics at low wattage).
- Under CPU load, `+12V` dipped (`12.10 V → 12.00 V`) while `+5V` rose (`5.14 V → 5.18 V`), which is typical of an older **group-regulated PSU** whose capacitors degrade over ~10 years and can trip intermittently at both idle and load.

---

## System Profile

| Component | Details |
|---|---|
| **Motherboard** | ASRock Z170 Pro4S (BIOS `P3.50`, `06/23/2016`) |
| **CPU** | Intel Core i5-6600K @ 3.50 GHz (3.90 GHz Turbo, 4 cores) |
| **Memory** | 16 GB DDR4 |
| **Discrete GPU** | AMD Radeon RX 480 / RX 580 (`1002:67df`) — **missing from PCIe since Dec 14, 2025** |
| **Active GPU** | Intel HD Graphics 530 (`i915`), connected via motherboard HDMI (`HDMI-A-1`) |
| **Storage** | Samsung SSD 850 EVO 250GB (`/dev/sda`), WDC WD10EZEX 1TB HDD (`/dev/sdb`) |
| **OS / Kernel** | Ubuntu 20.04.4 LTS (`5.4.0-110-generic`) |

---

## Investigation Findings (Dec 13, 2026)

### 1. Crash Timeline & Pattern

- **2024 – May 2025:** Every recorded boot shut down cleanly.
- **Jun 8, 2025 – Jan 2, 2026:** **27+ abrupt hard crashes** out of 51 completed boots across June, October, December, and January.
- **No consistent uptime or workload trigger:** Crashes happened ~2.5s into boot, ~10s into boot, ~37s in (idle at login screen), 5–25 minutes in, and after 3+ hours of normal use.
- **Crash-loop clustering:** A typical pattern was a longer run followed immediately by rapid back-to-back crashes:
  - Example (**Jan 2, 2026**, on Intel iGPU only): ran `3h 01m` → hard crash → crashed again at `37s`, `2.8s`, and `25m 37s` → then ran cleanly for `4h 17m`.
- **No software or hardware error logs before any crash:**
  - `0` kernel panics, oopses, or call traces
  - `0` Machine Check Exceptions (MCEs) or EDAC memory errors
  - `0` CPU thermal-throttling warnings
  - `0` SATA/SSD I/O errors or OOM kills
  - `0` spurious `Power key pressed` events in `systemd-logind`
- **Hard power-loss forensics:**
  - Raw `NULL` (`\x00`) bytes found in rotated logs from ext4 delayed allocation interrupted mid-write: `/var/log/kern.log.3.gz` (3,730 bytes), `/var/log/syslog.4.gz` (3,682), `/var/log/syslog.6.gz` (1,039), `/var/log/syslog.7.gz` (2,549), plus corrupted journal entries (`Bad message`).

### 2. AMD GPU Disappearance (Dec 13–14, 2025)

Logs recorded a clear sequence before the AMD card vanished:

1. **Through Dec 13, 2025 (15:24):** AMD RX 480/580 (`01:00.0`) enumerated normally on PCIe x16; Intel iGPU was disabled.
2. **Dec 13 (16:58) – Dec 14 (00:23):** Intel HD Graphics 530 (`00:02.0`) appeared alongside the AMD card, and the AMD card's PCIe link dropped to **Gen1 (`2.5 GT/s`)** instead of Gen3 (`8 GT/s`).
3. **Dec 14 (18:02) onward (including Jan 2 and Dec 13, 2026):** The AMD card disappeared completely from PCIe bus `01` (`00:01.0` bridge shows no device behind it).

> **Note:** PCIe detection happens in hardware/BIOS before any OS driver loads—drivers are *not* needed for `lspci` to see a working, powered GPU. If the card is still physically in the case, it is either unpowered (unplugged/failed 6-pin or 8-pin PCIe power), unseated, dead, or in a dead PCIe slot.

### 3. Storage SMART Health — Passed

Both drives are healthy and not causing the crashes:

| Drive | Status | Bad / Pending Sectors | UDMA CRC Errors | Power-On Hours | Notable |
|---|---|---|---|---|---|
| **Samsung 850 EVO 250GB** | Passing | `0` | `0` | `21,654 h` | `93%` wear life remaining, `37°C` |
| **WDC WD10EZEX 1TB** | Passing | `0` | `0` | `19,935 h` | **`48` emergency power-off retracts**, `28°C` |

### 4. CPU Thermal & Stability Test — Passed

Ran a 30-second 4-core CPU + 1 GB RAM load at full **3.9 GHz** turbo:

- **Idle baseline:** Package `26.0°C` (Cores `24–25°C`), PCH `31.5°C`
- **30s load peak:** Package `56.0°C` (Cores `48–56°C`), PCH `32.0°C`
- **Cooldown (+5s):** Dropped back to `30.0°C` (Cores `27–28°C`)
- **Thermal throttles / kernel errors:** `0` / none

CPU cooler and thermal paste are working properly.

### 5. Motherboard Voltages (`nct6791-isa-0290`)

Sampled live at idle and under 10 seconds of all-core CPU load:

| Channel | Rail (ASRock Z170 scaling) | Idle | Load | ATX Spec / Notes |
|---|---|---|---|---|
| `in0` (`×2`) | **CPU Vcore** | `0.86–1.20 V` | `1.168 V` | Steady |
| `in4` (`×12`) | **+12V** | `12.10 V` | `12.00 V` (`-0.10 V`) | `11.40–12.60 V` — OK |
| `in1` (`×3`) | **+5V** | `5.14 V` | `5.18 V` (`+0.05 V`) | `4.75–5.25 V` — OK, slightly high |
| `in2` / `in3` | **AVCC / +3.3V** | `3.344 V` | `3.328 V` | `3.14–3.47 V` — OK |
| `in7` | **3VSB** (Standby) | `3.264 V` | `3.264 V` | `3.14–3.47 V` — OK |
| `in8` | **Vbat** (CMOS CR2032) | `3.07–3.09 V` | `3.07–3.09 V` | Healthy (~3.0 V) |
| `in12` | **DRAM** | `1.216 V` | `1.216 V` | Healthy (DDR4 1.2 V) |
| `fan1` / `fan2` | **Fans** | `1070 / 1700 RPM` | `1070 / 1700 RPM` | Steady |
| `SYSTIN` / `CPUTIN` | **Board / Socket** | `26°C / 25°C` | `26°C / 27°C` | Cool |

> **Ignore these normal `nct6791` quirks on ASRock Z170:**
> - `ALARM` on voltage lines with `(min = +0.00 V, max = +0.00 V)` — BIOS doesn't program alarm limits.
> - `AUXTIN1: +127.0°C` — unconnected thermistor pin.
> - Software sensors only read ~1 Hz DC averages; they **cannot** catch millisecond voltage droops, high-frequency ripple, or a sudden `PWR_OK` / `RESET` drop.

### 6. Why It Sometimes Runs Fine for Hours (and Temperature Effects)

- **Intermittent thresholds:** Aging capacitors and marginal PSU protection circuits often work fine for hours until a specific load swing, deep idle transition (`C6/C7s/C8` are enabled), or internal temperature tips them over.
- **Lower load right now:** With the AMD GPU offline/unpowered, total system draw and PSU heat are much lower than before.
- **Warm vs. cold:** Warmer internal temps (after hours of runtime or in summer) push failing PSU/VRM components closer to tripping—explaining why long runs were followed by rapid crash loops. Crashes occurred in both summer (June) and winter (Dec/Jan), so cool weather only buys margin; it doesn't fix the root cause.

---

## Hardware & BIOS Action Checklist

Before doing anything risky, **back up important files** while the system is stable.

> **Avoid while power is unstable:**
> - **Do NOT flash/update the BIOS** — a sudden power cut mid-flash will brick the motherboard.
> - **Skip big `apt upgrade` / kernel updates** — on Dec 12 the PC hard-crashed mid-upgrade while installing a kernel.

### BIOS Checks (ASRock Z170 Pro4S — `P3.50`)

- [ ] **Disable deep CPU idle C-states *(best software-side PSU test)*:** `Advanced → CPU Configuration` → disable **CPU C6 / C7 / C8** (or set **Package C State Support** to **Disabled**). If idle crashes stop, that strongly confirms the PSU is tripping on Skylake low-load transitions.
- [ ] **Check `H/W Monitor`:** Confirm BIOS's own **+12V** (`11.4–12.6 V`), **+5V** (`4.75–5.25 V`), **+3.3V** (`3.14–3.47 V`), and **Vcore** readings are in spec.
- [ ] **Verify stock clocks (`OC Tweaker`):** Confirm no leftover CPU overclock or aggressive RAM XMP profile.
- [ ] **Check `Advanced → Chipset Configuration`:** Note **Primary Graphics Adapter** and **IGPU Multi-Monitor**. Keep onboard graphics enabled while the monitor is plugged into the motherboard HDMI.

### Physical Inspection (Power off + flip PSU switch OFF first)

- [ ] **Check the AMD GPU:** Is it still in the PCIe x16 slot? Is its 6-pin/8-pin PSU power cable firmly plugged in? If yes, watch at boot to see if its fans/LEDs turn on at all.
- [ ] **Reseat power cables:** Unplug and firmly reseat the **24-pin ATX** and **8-pin CPU (EPS)** connectors on the motherboard (and PSU side if modular).
- [ ] **Rule out a sticky reset button:** Temporarily unplug the 2-pin **`RESET SW`** cable from the motherboard front-panel header. (Unlike the power button, a flaky reset switch reboots instantly with zero OS log.)
- [ ] **Inspect PSU & motherboard:**
  - Note the **PSU brand, wattage, and age**. Check that the PSU fan spins freely and isn't clogged with dust.
  - Look around the CPU socket and motherboard for any **bulging or leaking capacitors**.
- [ ] **If testing the AMD GPU again:** Try reseating it or testing the motherboard's **second PCIe x16 slot** (only after confirming power stability).

### Definitive Isolation Tests (If Crashes Return)

1. **Swap in a known-good PSU** *(strongest test)*:
   - Crashes stop → **PSU was the culprit.**
   - Still hard-resets with a good PSU and `RESET SW` unplugged → **Motherboard (VRM/chipset) is the culprit.**
2. **Test disabling Skylake deep idle C-states** *(if crashes happen mainly at idle)*:
   - In ASRock BIOS, disable **CPU C6/C7/C8** states, *or* test adding `intel_idle.max_cstate=1` to the Linux kernel boot line in GRUB. If idle crashes disappear, the PSU is failing Skylake zero-load cross-regulation.

---

## Crash Runbook (Run Right After a Crash)

If the computer crashes again, reboot into Linux and run through these quick checks.

### 1. Confirm Whether the Last Boot Crashed Abruptly or Shut Down Cleanly

```bash
# Check the last 30 lines of the previous boot (-1)
journalctl -b -1 -n 30 --no-pager
```

- **Clean shutdown:** Ends with `Reached target Power-Off` / `Reboot` / `Journal stopped`.
- **Hard power-cut / reset:** Stops mid-sentence on routine background activity (cron, dbus, systemd) with no shutdown sequence.

### 2. Check Recent Boot History & Crash Clustering

```bash
# Recent boots with start/end times
journalctl --list-boots --no-pager | tail -n 15

# Login/reboot history (shows "crash" if user session ended abruptly)
last -x -n 20
```

### 3. Check for Kernel Panics, Hardware Errors (MCE), Thermal, or Disk Errors

```bash
# Kernel warnings & errors from the crashed boot
journalctl -b -1 _TRANSPORT=kernel -p warning --no-pager

# Search previous + current boot for hardware/MCE/thermal/storage errors
journalctl -b -1 -b 0 _TRANSPORT=kernel --no-pager \
  | grep -iE "mce|machine check|hardware error|panic|oops|call trace|thermal|throttl|overheat|edac|i/o error|ata[0-9].*(err|fail|reset)|ext4-fs error|oom|amdgpu.*(err|hang|reset)|i915.*(err|hang|reset)"
```

> **Tip:** Check CPU thermal throttle counters for the current boot too:
> ```bash
> grep . /sys/devices/system/cpu/cpu*/thermal_throttle/*
> ```

### 4. Check Whether the Discrete GPU Is Detected

```bash
lspci -nn | grep -iE "vga|3d|display|01:00"
```

- Only `Intel HD Graphics 530` (`00:02.0`) → AMD GPU is still invisible on PCIe.
- `1002:67df` (`01:00.0`) appears → AMD GPU is detected.

### 5. Check Live Temps, Fans, and Motherboard Voltages

```bash
sudo modprobe nct6775 && sensors
```

Quick scaling reference for **ASRock Z170 Pro4S (`nct6791-isa-0290`)** if unconfigured:
- `in0 × 2` = **Vcore** (normal: ~`0.7–1.35 V`)
- `in4 × 12` = **+12V** (ATX spec: `11.40–12.60 V`)
- `in1 × 3` = **+5V** (ATX spec: `4.75–5.25 V`)
- `+3.3V` / `AVCC` (ATX spec: `3.14–3.47 V`)
- `Vbat` (healthy CMOS battery: `> 2.9 V`)

<details>
<summary>Optional: make <code>sensors</code> display scaled voltages permanently</summary>

Create `/etc/sensors.d/asrock-z170-pro4s.conf`:

```text
chip "nct6791-isa-0290"
    label in0 "Vcore"
    compute in0 @*2, @/2

    label in1 "+5V"
    compute in1 @*3, @/3

    label in4 "+12V"
    compute in4 @*12, @/12

    ignore temp4
```

And auto-load the module on boot:
```bash
echo nct6775 | sudo tee /etc/modules-load.d/nct6775.conf
```

</details>

### 6. Check Drive SMART Health (No `smartctl` Needed)

```bash
udisksctl dump | grep -E "Model:|SmartFailing:|SmartNumBadSectors:|SmartTemperature:|SmartSelftestStatus:"
```

---

## Quick Decision Table

| What you see after a crash | Likely meaning | Next move |
|---|---|---|
| Instant log cutoff, **0** kernel/MCE errors (same as 2025–2026) | PSU rail/PWR_OK drop, motherboard VRM, or reset switch | Unplug `RESET SW`; test with a known-good PSU |
| `Machine check` / `Hardware Error` in kernel log | CPU, RAM, or unstable Vcore/VRM | Check BIOS voltage/XMP settings, run Memtest86+ |
| `temperature above threshold` or throttle count > 0 | Overheating | Check CPU fan/cooler mount and dust |
| `ataX` / `EXT4-fs error` / `I/O error` or bad SMART sectors | Failing drive or SATA cable | Back up immediately, swap SATA cable/port or replace drive |
| `+12V` outside `11.4–12.6 V` or `+5V` outside `4.75–5.25 V` | Failing PSU | Replace PSU immediately |
