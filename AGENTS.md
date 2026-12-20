# AGENTS.md

Guidance for AI coding agents and contributors working in this repository.

## Project Purpose & Target Hardware

`zenpower` is a lightweight Linux power-management, telemetry, RGB, and input-tuning suite for the **ASUS ROG Flow Z13 (`GZ302EA`, AMD Ryzen AI Max / Strix Halo)**.

Hardware-specific identifiers baked into this repo:
* **Strix Halo SMU PM Table:** version `0x0064020c` (little-endian `0c026400`), 3664 bytes, read from `/sys/kernel/ryzen_smu_drv/pm_table` in `bin/zenpower-mon` and `bin/zenpower-tuner.in`.
* **PCI devices managed for runtime PM (`PCI_PM_DEVS`):**
  * `0000:c2:00.0` — MediaTek MT7925 Wi-Fi (`mt7925e`)
  * `0000:c3:00.0` — KIOXIA BG6 NVMe (`nvme`)
  * `0000:c4:00.7` — AMD Sensor Fusion Hub (`pcie_mp2_amd`)
* **Rear display window RGB controller:** USB HID `0B05:18C6` `input0` (ASUS Aura 64-byte feature reports `0x5A` / `0x5D` via `HIDIOCSFEATURE`), controlled by `bin/z13-rgb`.
* **Detachable folio keyboard/touchpad:** USB `0B05:1A30`, marked `ID_INPUT_TOUCHPAD_INTEGRATION=internal` in `udev/hwdb.d/71-touchpad-z13.hwdb` so `libinput` enables Disable-While-Typing.

## Repository Layout & Build Model

* `*.in` files (`bin/zenpower-tuner.in`, `bin/zenpower-watch.in`, `bin/zenpower-check.in`, `lib/zenpower-hw.sh.in`, `systemd/*.service.in`) are templated with `@PREFIX@`, `@BINDIR@`, `@DATADIR@`, `@SYSCONFDIR@`, `@SYSTEMD_UNITDIR@`, `@UDEV_DIR@`.
* Hardware profiles live in `profiles/*.conf` (installed to `@DATADIR@/zenpower/profiles.d/`; local overrides in `@SYSCONFDIR@/zenpower/profiles.d/` take precedence) and are matched via DMI (`sys_vendor`, `product_name`, `board_name`) in `lib/zenpower-hw.sh.in`.
* **Safe on unsupported hardware:** When no profile matches (and `FORCE_PROFILE` is unset), both `zenpower-tuner` and `zenpower-watch` must exit `0` without modifying system state, and `zenpower-watch.service` uses `Restart=on-failure` so it stays cleanly stopped with zero overhead on non-matching hardware.
* `Makefile` renders templates into `build/` via `sed` and tracks build variables in `build/.build-vars` so switching `PREFIX` (e.g. `/usr/local` vs `/usr`) automatically regenerates outputs.
* **Never hardcode `/usr/local/bin` or `/etc/systemd/system`** in templated scripts or unit files — always use the `@...@` tokens so Gentoo/distro `PREFIX=/usr` installs resolve cleanly.
* `make install` must remain **100% `DESTDIR`-safe** and non-destructive:
  * Never call `systemctl`, `udevadm`, `systemd-hwdb`, or `sysctl` inside `install` — keep all live-host side effects in `make activate`.
  * Never overwrite an existing `$(DESTDIR)$(SYSCONFDIR)/zenpower.conf` unless `FORCE_CONF=1`.

## Required Verification Before Finishing Changes

Always run:
```bash
make clean
make check
make PREFIX=/usr DESTDIR=/tmp/zenpower-stage install
```
Confirm:
1. `make check` passes (`bash -n`, `python3` `py_compile`, and zero leftover `@...@` tokens in `build/`).
2. Staged `/usr` install places binaries in `/usr/bin`, shared profile helpers in `/usr/share/zenpower`, units in `/usr/lib/systemd/system`, udev files in `/usr/lib/udev/{rules.d,hwdb.d}`, and config in `/etc/zenpower.conf` (zero global `/usr/lib/sysctl.d` drop-ins).
3. Clean up `/tmp/zenpower-stage` and `build/` (or leave `build/` ignored via `.gitignore`).

## Key Behavioral Invariants

* **Profile-scoped extra powersave:** All aggressive power tunables (`powersupersave`, PCI runtime PM `auto`, Wi-Fi TX cap, CPU boost off, Panel ABM) are gated by `/etc/zenpower.conf` flags AND must apply **only** when GNOME's active profile is `power-saver`, cleanly reverting to safe defaults in `balanced` and `performance`.
* **Anti-race 20 s settle pass:** On `s2idle` resume and AC transitions, ASUS EC / `amd-pmf` can overwrite `ryzenadj` SMU limits several seconds after wake. `zenpower-tuner --settle` performs an immediate pass (2 s) followed by a second pass at `SETTLE_DELAY_SEC` (default 20 s). Do not remove the delayed pass.
* **Unbuffered D-Bus monitoring:** `bin/zenpower-watch.in` must pipe `gdbus monitor` through `stdbuf -oL` so profile-change events are never held in a 4 KiB libc buffer, and wait ~1 s before invoking `zenpower-tuner --no-delay` so `power-profiles-daemon` finishes its own writes first.
* **Zero persistent writes in `bin/zenpower-bench`:** `zenpower-bench` is strictly a RAM-only A/B tester; all changes must be reversible via `--revert` or reboot.
* **No external Python dependencies:** `bin/zenpower-mon` and `bin/z13-rgb` must remain pure Python 3 stdlib so packaging stays minimal.
