# Dynabook X40-J fingerprint reader on Linux

Research notes, hardware captures and setup scripts for the fingerprint reader in
this machine: a **Dynabook Portégé X40-J** (`X40J`), running **Omarchy** (Arch-based).

The goal is to get the sensor readable by `fprintd` so it can be used for login,
lock screen and `sudo` / polkit authentication.

## TL;DR

| Item | Value |
|------|-------|
| Machine | Dynabook Portégé X40-J |
| Sensor (USB) | `06cb:00d4` Synaptics, Inc. |
| Marketing name | Synaptics SecurePad (fingerprint + glass touchpad) |
| Kernel driver bound | none (vendor-specific USB interface) |
| Upstream `libfprint` support | **No** - ID is not in the supported devices list |
| Working Linux driver today | **None published** as of 2026-12 |
| Best lead | `synaTudorMiS` (Synaptics Tudor match-in-sensor) |
| Open upstream request | `synaTudor` issue #53 (Dynabook, same ID) |

So: `fprintd` itself is fine, but the low-level driver (`libfprint`) has no
support for this sensor yet. Installing `fprintd` alone will end in
`No devices available`. The realistic route is to extend one of the Synaptics
Tudor driver projects, or wait for upstream support.

## Hardware identification

```
$ lsusb
Bus 003 Device 005: ID 06cb:00d4 Synaptics, Inc.

$ lsusb -d 06cb:00d4 -v | head
Bus 003 Device 005: ID 06cb:00d4 Synaptics, Inc.
...
bDeviceClass          255 Vendor Specific Class
bDeviceSubClass        16
bDeviceProtocol       255
bcdDevice             0.00
iManufacturer         0
iProduct              0
iSerial               1 c716879959f6
```

USB descriptor summary:

* one vendor-specific interface (class `ff/00/00`), no kernel driver bound
* 3 endpoints: bulk OUT 64 B, bulk IN 64 B, interrupt IN 8 B
* no product/manufacturer string descriptors
* the only Linux driver ever loaded for it is the userspace `usbfs` claim made
  by `libusb` once something (e.g. `fprintd`) opens it

The Windows driver name for this device is **`Synaptics UWP WBDI`**
(`synawudfbiousbuwp.inf`, hardware ID `USB\VID_06CB&PID_00D4`), which is the
same Windows driver family used by the Synaptics Tudor match-in-sensor devices.
Linux-hardware.org accordingly labels `06cb:00d4` "Synaptics UWP WBDI", lists it
in Dynabook Portégé X40-J and X30W-J machines, and records failed fingerprint
probes on stock Linux.

## What is in here

```
docs/
  hardware.md          USB/sysfs captures and how to re-read them
  support-status.md    what upstream and community projects say about 06cb:00d4
  driver-options.md    every driver route, with effort and risk
  fprintd-and-pam.md   how fprintd + PAM work, incl. Omarchy specifics
  experiment-log.md    what was checked on this machine and what to try next
  resources.md         links to projects, issues, wikis, packages
scripts/
  probe-hardware.sh    re-collect the hardware captures
  check-fprintd.sh     inspect fprintd state and device visibility
  pam-fingerprint.sh   dry-run/apply PAM entries for sudo + polkit
                       (5 s window, howdy-aware insertion; backed up)
captures/
  lsusb-06cb-00d4.txt  full USB descriptor dump
  udevadm-06cb-00d4.txt
  system.txt
  fprint-state.txt
```

## Quick start

```bash
# 1. Re-check the hardware
./scripts/probe-hardware.sh

# 2. See whether fprintd can see a reader (after installing fprintd)
./scripts/check-fprintd.sh

# 3. Once a driver works and a fingerprint is enrolled:
./scripts/pam-fingerprint.sh          # dry run: show what would change
./scripts/pam-fingerprint.sh --apply  # edit /etc/pam.d/sudo and polkit-1
```

The Omarchy-native equivalent of step 3 is:

```bash
omarchy setup security fingerprint
```

It installs `libfprint-git` + `fprintd`, enrolls a finger, and then calls
`omarchy-apply-fingerprint-pam` (sudo + polkit) and `omarchy-apply-lock`
(lock screen). It detects this sensor, but enrollment will fail until a
driver supports it.

## Authentication flow on this laptop (with the IR face camera)

The machine also runs the other biometric — the Windows Hello IR camera
with face recognition, set up by
[dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy).
The two are wired into one combined PAM stack for `sudo` and the lock
screen, with **fingerprint taking precedence**:

```text
1. fingerprint   pam_fprintd.so max-tries=1 timeout=5
                 ├─ touch within 5 s → authenticated, camera never engages
                 └─ window expires without a match → fall through
2. IR face check howdy's pam.py (emitter strobes, camera streams while scanning)
                 ├─ face matched → authenticated
                 └─ no match / timeout / no camera → fall through
3. password      always available as the last resort
```

Notes:

* The 5 s window is honored because this fork's `pam_fprintd.c` sets
  `MIN_TIMEOUT 1` (upstream clamps `timeout=` at 10).
* Both biometric lines are `sufficient`: the first success wins. The
  camera + emitter never run while the fingerprint window is open.
* The howdy installer owns the combined stack in `/etc/pam.d/sudo` and
  `/etc/pam.d/omarchy-lock-password`; `scripts/pam-fingerprint.sh`
  inserts/normalizes the same fingerprint line (above the howdy line,
  below the `#%PAM-1.0` header), so re-running either installer
  converges on the same stack. Details:
  [fprintd-and-pam.md](docs/fprintd-and-pam.md).

## Security notes (read before enabling)

* Fingerprint auth for `sudo`/polkit is convenient but weaker than a password:
  a fingerprint can be replayed by any process that can reach the sensor, and
  PAM `sufficient` entries short-circuit the rest of the auth stack. The
  ArchWiki documents this and references CVE-2024-37408. Keep the password
  prompt as a fallback and do not make fingerprint the only factor.
* Some Synaptics drivers run the vendor's Windows driver through a Win32 shim.
  They are proprietary blobs; project authors warn about bricked sensors and
  lost Windows Hello pairing data. Dual-boot users should back up / decide
  before pairing.
