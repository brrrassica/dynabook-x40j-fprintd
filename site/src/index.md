# Fingerprint login on the Dynabook X40-J

This project makes the **Synaptics SecurePad fingerprint reader** of the
Dynabook Portégé X40-J (`06cb:00d4`) work on Linux, end to end: touch the
sensor to unlock `sudo`, approve polkit prompts, and unlock the lock
screen — with the password always kept as fallback.

It is the fingerprint half of the X40-J biometric setup; the other half
(IR face recognition) is
[dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy).
When both are installed, the finger gets a 5-second window first and the
camera only engages after it expires.

**Working today on this machine** (Omarchy/Arch):

| Ability | Status |
|---|---|
| Sensor recognized by `fprintd` | ✅ |
| Enroll / verify two different fingers | ✅ |
| Pairing survives daemon restarts and reboots | ✅ |
| `sudo` with fingerprint (password fallback) | ✅ |
| polkit prompts (desktop auth dialogs) with fingerprint | ✅ |

Upstream `libfprint` does **not** support this sensor — no distro package
gets you there. The driver here is a userspace `libfprint` driver based
on the `synaTudorMiS` project with this USB ID added, plus a patched
`fprintd` that persists the sensor pairing (without that patch every
daemon restart would silently invalidate all enrolled fingers).

## Requirements

- Dynabook Portégé X40-J (other Synaptics Tudor match-in-sensor machines
  with `06cb:00d4` should work the same; other IDs are untested)
- Omarchy or Arch Linux
- Firmware **10.1** on the sensor (what X40-J units ship; the driver
  rejects newer firmware revisions)
- **Dual-boot with Windows?** Read [the pairing warning](install.html#read-this-first-dual-boot-windows)
  before installing — Linux pairing replaces the Windows one on the sensor.

## Install

Head to the **[Install guide](install.html)** — about 30 minutes, mostly
build time. Everything is userspace; no kernel patches, no proprietary
blobs executed.

Then: **[Daily use](use.html)** — enroll fingers, wire up `sudo`, the
lock screen, and the combined fingerprint + face + password flow.

Curious what's under the hood? **[How it works](how.html)**. The full
reverse-engineering trail lives in the
**[research notes](research.html)**.
