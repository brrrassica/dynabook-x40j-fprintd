# Driver development plan

Status: **completed** — the end state is described in
[how.md](how.md); the chronological record is
[experiment-log.md](experiment-log.md). Kept for the decision trail.

One commit per phase; each phase must leave the repo in a
state that can be rolled back independently.

## What kind of driver this is

This is **not a kernel driver**. The sensor has no kernel driver bound and
libfprint drives fingerprint readers from userspace through libusb (`usbfs`).
The target stack is:

```
fprintd  ->  libfprint  ->  new driver (libusb)  ->  06cb:00d4
```

`/usr/src/linux-omarchy` (kernel 7.3.6) is present on this machine, but kernel
source should only matter if a USB quirk/reset is needed. The kernel already
enumerates the device correctly; the missing piece is the userspace protocol
driver.

## Safety model

The sensor stores pairing data and templates on-chip. Synaptics driver
projects warn about bricked sensors and invalidated Windows Hello pairings.
Rules for this project:

1. Read-only USB commands first; never send a command whose meaning is unknown.
2. No pairing/enrollment until the protocol map explains the command.
3. Keep a copy of the original Windows pairing state and a recovery path.
4. Every risky experiment is its own commit, with the exact command and
   observed output recorded in `docs/experiment-log.md`.
5. Prefer a scratch template database in `/tmp` over `/var/lib/tudor` until the
   driver is proven.

## Required inputs (blocking)

| # | Input | Have it? | Notes |
|---|-------|----------|-------|
| 1 | Windows driver package for `USB\VID_06CB&PID_00D4` | **No** | `Synaptics UWP WBDI`, INF `synawudfbiousbuwp.inf`. Needed for DLL analysis and relink. Official source: Dynabook support for X40-J. |
| 2 | USB protocol capture of Windows enroll/verify | **No** | Requires a Windows host/VM with USB passthrough + USBPcap/Wireshark, or static RE of the DLL. |
| 3 | Windows host or VM | **No** | Machine is single-boot Omarchy (LUKS/btrfs NVMe, no Windows partition). `qemu`/`libvirt` are not installed; `podman`/`docker` exist but cannot pass through this USB device easily. |
| 4 | Approval for pairing experiments | **No** | Pairing can invalidate Windows Hello and (worst case) brick the sensor. |
| 5 | Root access for package installs | Needs user | `sudo` requires a password in this session. |

Without #1 and #2 (or a static-RE substitute for #2), a from-scratch driver
would be guessing. Items I can work on in the meantime are listed below.

## Tooling

Present: `gcc`, `pkg-config`, `git`, `python3`, `7z`, `objdump`, `strings`,
libusb 1.0.30, glib 2.90, OpenSSL 4.1, NSS 3.134, json-glib, libcap, libseccomp,
dbus, libudev, podman, docker.

Missing (install when root access is available):

```bash
sudo pacman -S --needed meson ninja gusb innoextract
# optional, for analysis:
#   ghidra / radare2 / rizin (AUR or pacman), wireshark-qt, usbmon (kernel module)
python3 -m venv .venv
.venv/bin/pip install pyusb capstone pefile
```

## Phases and commits

### Phase 0 - research baseline (done, commit 1)

Hardware captures, support status, options, PAM notes, scripts.

### Phase 1 - source inventory and build environment (next)

* Clone the reference trees into `work/` (gitignored): `synaTudorMiS`,
  `vojtapl/libfprint`, `synaTudor`.
* Record commit hashes and file maps in `docs/driver-development-plan.md`.
* Confirm libfprint builds with the installed dependencies (needs meson/ninja).
* Commit: notes only, no code.

### Phase 2 - vendor driver acquisition and inventory

* Obtain the Dynabook Windows package (user input needed).
* Extract with `7z`/`innoextract` into `vendor/` (gitignored - proprietary).
* Inventory: INF device IDs, DLL versions, which DLL talks to USB
  (`synaWudfBioUsbUwp*.dll`), hashes.
* Commit: `docs/vendor-driver.md` with names/hashes, never the binaries.

### Phase 3 - protocol map

* Static analysis (Ghidra/objdump) of the USB DLL, cross-referenced with
  `synaTudorMiS/rev` notes and the Thomas Lambertz writeup.
* Optional dynamic capture if a Windows host becomes available.
* Deliverable: `docs/protocol.md` - command IDs, framing, init sequence,
  enroll/verify flows, TLS/pairing handshake.
* Commit per command group.

### Phase 4 - userspace prototype

* Python + pyusb prototype against the real device, read-only commands only.
* `scripts/fp-probe.py`: print firmware/version/status using only commands
  already documented as safe.
* Commit per working command, with recorded output.

### Phase 5 - libfprint driver skeleton

* Fork `vojtapl/libfprint`, register `06cb:00d4`, implement `open/close/probe`.
* No enrollment yet; `fprintd-list` should at least show a device.
* Commit: skeleton + udev rule.

### Phase 6 - enroll/verify

* Implement `enroll`/`verify`/`identify` against the protocol map.
* Test with a scratch database.
* Commit per callback.

### Phase 7 - production integration

* Install TOD module, configure fprintd, enroll.
* PAM via `scripts/pam-fingerprint.sh` (sudo + polkit) and Omarchy lock.
* Document rollback in `docs/experiment-log.md`.

## Work that can start now

* Write the libfprint driver skeleton and probe harness.
* Read the reference driver sources and extract the parts that are
  device-independent (USB framing, TLS channel, template storage).
* Prepare the vendor-driver analysis checklist.

## Open questions for the owner

1. Can you provide the Dynabook Windows fingerprint driver package (or run
   the official installer on a Windows machine and copy the DriverStore
   folder)?
2. Is there access to any Windows machine/VM where the sensor works, for a USB
   capture?
3. Do you accept the pairing/bricking risk, or should the project stop at
   protocol documentation until a safe recovery path exists?
