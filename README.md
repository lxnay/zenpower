# zenpower

Power management, telemetry, RGB lighting, and input tuning suite for Linux on the **ASUS ROG Flow Z13 (2025/2026 `GZ302EA`, AMD Ryzen AI Max / Strix Halo)**.

Designed for clean distro-wide packaging (Gentoo / matrixOS ebuilds, standard `PREFIX`/`DESTDIR` installs) and zero-bloat operation alongside `power-profiles-daemon` on **GNOME, COSMIC, KDE**, or any other desktop environment.

**Safe to enable by default on multi-hardware OS images:** `zenpower` uses an extensible DMI hardware profile registry (`profiles/*.conf`). On supported hardware (currently `ASUS ROG Flow Z13 GZ302EA`), it activates automatically; on any other laptop or desktop, `zenpower-tuner` and `zenpower-watch` cleanly exit `0` with zero changes and zero background overhead (`Restart=on-failure`).

### What It Solves

| Area | Typical stock Linux issue on `GZ302EA` | With `zenpower` |
|---|---|---|
| **Idle / light battery draw** | ~18–24 W (~2.5–3 h on 62 Wh), fans spinning | **~5.6–9.5 W** (~6.5–11 h), **0 RPM** fans |
| **GNOME Power Saver** | Leaves PCIe ASPM, PCI runtime PM, Wi-Fi TX, CPU boost, Panel ABM, and SMU limits untouched | Automatically applies flag-gated extra powersave tunables in `power-saver` and reverts them in `balanced` / `performance` |
| **Suspend/resume SMU drift** | ASUS EC resets SMU PPT limits to 31–55 W after `s2idle` resume | Dual-pass tuner (immediate + 20 s settle pass) keeps battery limits pinned |
| **Rear display window RGB (`0B05:18C6`)** | Always on (~0.6–0.8 W drain), not exposed in `/sys/class/leds` | Controlled directly via USB HID Aura feature reports (`z13-rgb`) |
| **Detachable folio touchpad (`0B05:1A30`)** | Tagged `external` by systemd `65-integration.rules`, breaking Disable-While-Typing | Tagged `internal` via udev hwdb (`71-touchpad-z13.hwdb`) so `libinput` DWT works |

---

## Repository Layout

```text
zenpower/
├── Makefile                        # Standard GNU Makefile (PREFIX, DESTDIR, SYSCONFDIR, etc.)
├── bin/
│   ├── zenpower-tuner.in           # Flag-gated AC/battery & power-profile tuner
│   ├── zenpower-watch.in           # Zero-CPU D-Bus watcher for GNOME power profile switches
│   ├── zenpower-check.in           # Plugged/unplugged health check verifier
│   ├── zenpower-mon                # Live battery + Strix Halo SMU PM table monitor & CSV logger
│   ├── zenpower-bench              # Non-persistent step-by-step A/B power savings benchmark
│   └── z13-rgb                     # USB HID controller for rear window RGB LEDs (0B05:18C6)
├── etc/
│   └── zenpower.conf               # Feature flag configuration (/etc/zenpower.conf)
├── lib/
│   └── zenpower-hw.sh.in           # Shared DMI hardware profile loader
├── profiles/
│   └── asus-rog-flow-z13-gz302ea.conf  # Extensible per-laptop hardware profiles
├── systemd/
│   ├── zenpower-tuner.service.in   # Boot / suspend / hibernate / AC udev oneshot unit
│   └── zenpower-watch.service.in   # Persistent power-profiles-daemon watcher unit
└── udev/
    ├── rules.d/99-zenpower.rules   # Triggers zenpower-tuner.service on AC0 plug/unplug
    └── hwdb.d/71-touchpad-z13.hwdb # Marks GZ302EA USB touchpad as internal for DWT
```

---

## Dependencies

### Runtime Userspace Dependencies

| Dependency | Used by | Gentoo atom |
|---|---|---|
| `bash` (>= 4.2) | `zenpower-tuner`, `zenpower-watch`, `zenpower-check`, `zenpower-bench` | `app-shells/bash` |
| `python3` (>= 3.8, stdlib only) | `zenpower-mon`, `z13-rgb`, `zenpower-tuner`, `zenpower-check` | `dev-lang/python:3` |
| `ryzenadj` | `zenpower-tuner`, `zenpower-bench` (SMU STAPM/PPT limits) | `sys-power/RyzenAdj` |
| `ryzen_smu` | Kernel module for `ryzenadj` & `zenpower-mon` | `app-admin/ryzen_smu` |
| `power-profiles-daemon` (`powerprofilesctl`) | `zenpower-tuner`, `zenpower-watch`, `zenpower-check` | `sys-power/power-profiles-daemon` |
| `systemd` + `udev` (`systemctl`, `udevadm`, `systemd-hwdb`) | Services, AC trigger, touchpad hwdb | `sys-apps/systemd` |
| `glib` (`gdbus`) | `zenpower-watch` (D-Bus profile monitoring) | `dev-libs/glib` |
| `coreutils` (`stdbuf`, `install`) | `zenpower-watch`, `Makefile` | `sys-apps/coreutils` |
| `util-linux` (`flock`) | `zenpower-tuner` (run serialization) | `sys-apps/util-linux` |
| `iw` | `zenpower-tuner`, `zenpower-bench` (Wi-Fi TX power) | `net-wireless/iw` |
| `procps` / `sysctl` | Sysctl reload (`make activate`) | `sys-process/procps` |
| `awk`, `sed`, `grep` | Shell scripts & `Makefile` | `sys-apps/gawk`, `sys-apps/sed`, `sys-apps/grep` |

### Build Dependencies

* GNU `make` (`sys-devel/make`)
* `sed` (`sys-apps/sed`)
* `bash` & `python3` (only needed for `make check`)

### Kernel Modules & Features

* `amd_pstate` in **`active`** (`amd-pstate-epp`) mode — **do not** boot with `amd_pstate=guided`
* `amdgpu` (with DPM & eDP `panel_power_savings`)
* `ryzen_smu` (out-of-tree kernel module providing `/sys/kernel/ryzen_smu_drv/pm_table` for `ryzenadj` & `zenpower-mon`)
* `asus-nb-wmi` / `asus-armoury`
* `hid-asus` + `hidraw` (for `z13-rgb`)

---

## Host Prerequisites (One-Time Setup)

These two host-level settings have the largest power impact and must be configured outside `zenpower`:

1. **Kernel command line**
   * **Remove** `amd_pstate=guided` (use the kernel default `amd_pstate=active` so `amd-pstate-epp` exposes `energy_performance_preference` to `power-profiles-daemon`).
   * **Add:**
     ```text
     workqueue.power_efficient=1 nmi_watchdog=0
     ```
2. **`power-profiles-daemon` GPU action** (persisted in `/var/lib/power-profiles-daemon/state.ini`):
   ```bash
   powerprofilesctl configure-action amdgpu_dpm --enable
   ```

---

## Build & Install

### Local Install (`/usr/local`, OSTree-friendly)

```bash
make
make check
sudo make install
sudo make activate
```

When `PREFIX=/usr/local` (the default), units, udev rules, hwdb, and sysctl configs install under `/etc/...` so it works cleanly on immutable/OSTree systems as well as standard distros.

### Distro / Prefix `/usr` Install (Packaging & Gentoo Ebuilds)

When `PREFIX=/usr`, paths automatically switch to FHS distro locations (`/usr/bin`, `/usr/lib/systemd/system`, `/usr/lib/udev`, `/usr/lib/sysctl.d`, `/etc/zenpower.conf`), all of which can be overridden individually:

```bash
make PREFIX=/usr
make PREFIX=/usr check
make PREFIX=/usr DESTDIR=/tmp/stage install
```

#### Example Gentoo Ebuild Snippet

```bash
inherit systemd udev

src_compile() {
	emake \
		PREFIX=/usr \
		SYSTEMD_UNITDIR="$(systemd_get_systemunitdir)" \
		UDEV_DIR="$(get_udevdir)" \
		SYSCTL_DIR="/usr/lib/sysctl.d"
}

src_test() {
	emake PREFIX=/usr check
}

src_install() {
	emake \
		PREFIX=/usr \
		SYSTEMD_UNITDIR="$(systemd_get_systemunitdir)" \
		UDEV_DIR="$(get_udevdir)" \
		SYSCTL_DIR="/usr/lib/sysctl.d" \
		DESTDIR="${D}" \
		install
	einstalldocs
}

pkg_postinst() {
	udev_reload
	systemd_reenable zenpower-tuner.service zenpower-watch.service
	ewarn "Run 'systemd-hwdb update && udevadm trigger /dev/input/event*' or reboot"
	ewarn "to activate the GZ302EA touchpad Disable-While-Typing hwdb quirk."
}
```

### Uninstall

```bash
sudo make uninstall              # preserves /etc/zenpower.conf
sudo make uninstall PURGE_CONF=1 # also removes /etc/zenpower.conf
```

---

## Configuration (`/etc/zenpower.conf`)

Every extra powersave tweak is individually flag-gated in `/etc/zenpower.conf` (`1` = enabled, `0` = disabled) and **only activates when GNOME is in `power-saver` mode** (automatically reverting in `balanced` / `performance`):

| Flag | Default | Effect in `power-saver` |
|---|---|---|
| `ENABLE_EXTRA_POWERSAVE` | `1` | Master toggle for all extra powersave tweaks below |
| `ENABLE_ASPM_SUPERSAVE` | `1` | Sets PCIe ASPM policy to `powersupersave` (`default` otherwise) |
| `ENABLE_PCI_RUNTIME_PM` | `1` | Sets PCI runtime PM `auto` for MT7925 Wi-Fi (`c2:00.0`), NVMe (`c3:00.0`), and AMD SFH (`c4:00.7`) |
| `ENABLE_WIFI_TXPOWER` | `1` | Caps Wi-Fi TX power to `WIFI_TXPOWER_MBM` (`1500` mBm = 15 dBm; hardware minimum applies) |
| `ENABLE_DISABLE_BOOST` | `1` | Disables CPU turbo boost (`boost=0`) |
| `ENABLE_PANEL_ABM` | `1` | Sets `amdgpu` eDP `panel_power_savings` to `PANEL_ABM_LEVEL` (`3`) |
| `ENABLE_SMU_BAT_CAP` | `1` | Caps battery SMU STAPM/Fast/Slow to `15 / 20 / 15 W` via `ryzenadj` |
| `ENABLE_KBD_BL_OFF_BAT` | `1` | Turns off folio keyboard backlight on battery |
| `ENABLE_REAR_RGB_OFF` | `1` | Always turns off rear window RGB (`0B05:18C6`) |
| `ENABLE_SYSCTL_TUNING` | `1` | Applies `vm.dirty_writeback_centisecs=1500` & `nmi_watchdog=0` (DMI-gated only) |
| `SETTLE_DELAY_SEC` | `20` | Second-pass settle delay on boot/resume/AC switch to avoid ASUS EC races |

Flip any flag live in one command:
```bash
sudo zenpower-tuner --set ENABLE_PANEL_ABM=0
sudo zenpower-tuner --set ENABLE_EXTRA_POWERSAVE=0
sudo zenpower-tuner --status
```

---

## Usage

```bash
# Live refreshing power + Strix Halo SMU telemetry dashboard
zenpower-mon
zenpower-mon --once
zenpower-mon -i 5 --csv battery_log.csv

# Full health verification (plugged or unplugged; exits non-zero on failure)
zenpower-check

# Non-persistent A/B benchmark of extra power tunables (RAM-only)
sudo zenpower-bench --step
sudo zenpower-bench --revert

# Manual rear window RGB control (0B05:18C6)
sudo z13-rgb off
sudo z13-rgb on -b 1 -c 00ffff
```

*(After installing `71-touchpad-z13.hwdb` and running `systemd-hwdb update`, detach and reattach the magnetic keyboard folio once — or reboot — so Mutter reloads `ID_INPUT_TOUCHPAD_INTEGRATION=internal`.)*

---

## Adding Support for Another Laptop (Pull Requests Welcome!)

Hardware-specific settings live in `profiles/*.conf` (installed to `/usr/share/zenpower/profiles.d/`, with local user overrides in `/etc/zenpower/profiles.d/`). To add a new laptop:

1. Read your DMI strings:
   ```bash
   grep -H . /sys/class/dmi/id/{sys_vendor,product_name,board_name}
   ```
2. Copy `profiles/asus-rog-flow-z13-gz302ea.conf` to `profiles/<vendor>-<model>.conf` and set:
   * `PROFILE_ID` & `PROFILE_NAME`
   * `DMI_SYS_VENDOR`, `DMI_PRODUCT_NAME`, `DMI_BOARD_NAME` *(extended regexes; empty = wildcard)*
   * `PROFILE_PCI_PM_DEVS=(...)` *(only PCI devices you've verified are stable with runtime PM `auto`)*
   * `PROFILE_BAT_*_MW` & `PROFILE_AC_FALLBACK_*_MW` *(or leave empty to skip `ryzenadj`)*
   * `PROFILE_PLATFORM_PROFILE_SYSFS`, `PROFILE_KBD_BACKLIGHT_LED`, `PROFILE_HAS_Z13_REAR_RGB=0`
3. Test locally (or force-test with `FORCE_PROFILE="<id>"` in `/etc/zenpower.conf`), run `make check`, and open a PR!

---

## License

MIT — see [LICENSE](LICENSE).
