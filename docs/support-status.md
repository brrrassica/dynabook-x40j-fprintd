# Support status for `06cb:00d4`

Checked 2026-12-09.

## Upstream libfprint: not supported

`libfprint`'s supported-device list (development version, fprint.freedesktop.org)
contains many Synaptics IDs (`06cb:00bd`, `00c2`, `00c4`, `00c6`, `00df`,
`00e9`, `00f0`, `00f9`, `00fc`, `0100`, `0103`, ... `01a4`) but **not
`06cb:00d4`**.

Upstream talks to supported Synaptics devices through its own synaptics driver
(Prometheus and match-on-chip variants). An unsupported ID is simply ignored by
`fprintd`, which reports `No devices available`.

## Linux-hardware.org

* Device page: <https://linux-hardware.org/?id=usb:06cb-00d4> - named
  "Synaptics UWP WBDI", class `ff-00-00`.
* Probes from Dynabook Portégé X40-J (Linux Mint 20.2 / 21), X30W-J,
  X30L-J, X50-G, Tecra A50-J and others are all recorded as **failed**.
* No kernel driver is known for the ID in any kernel version according to
  LKDDb.

## synaTudor (driver relinking project)

* <https://github.com/Popax21/synaTudor>
* Open issue **#53**: "Add support for Synaptics SecurePad 06cb:00d4
  (Dynabook X30W)" opened 2026-04-20 by `x9fish`.
  - Reporter says the device works on Windows but is not recognized on Linux.
  - Describes it as "Synaptics SecurePad (Optical Fingerprint + Glass
    Touchpad)", laptop Dynabook X30W 1145G7.
  - No comments, assignee or linked PR as of this writing.
* The project supports a small set of Tudor IDs out of the box (upstream
  README historically mentions `06cb:00be` as the tested one). Other IDs are
  added by forks/patches, e.g. `00da`, `00fd`.

## synaTudorMiS (Tudor match-in-sensor driver)

* <https://github.com/vojtapl/synaTudorMiS>
* A prototype `libfprint` driver for Synaptics Tudor match-in-sensor devices.
  Author says it "just works" on their `06CB:00FF` but is not actively
  developed.
* "Most likely supported devices" list includes `06CB:00BE`, `00F3`, `00C9`,
  `00D1`, `00E7`, `00FF`, `0124`, `0169`, and `06CB:00D6` (Kensington).
  `00D4` is **not** listed, but the README explicitly says other UWP WBDI
  devices can be tried by adding the VID/PID pair to `synatlsmoc.c`.
* Also mentions a tested Dynabook Satellite Pro L50-G (`00EB`), so Dynabook
  hardware is not foreign to the project.

## Omarchy

* `omarchy-hw-fingerprint` returns success on this machine (it matches the
  `06cb` vendor ID with no kernel driver bound), so Omarchy offers fingerprint
  setup.
* `omarchy setup security fingerprint` installs `libfprint-git` + `fprintd`
  from the Omarchy repo (pinned upstream snapshot) and enrolls a finger.
  Because `06cb:00d4` is not in the driver tables, enrollment cannot succeed
  until the driver is extended.
* Omarchy's `libfprint-git` is described as "pinned upstream snapshot with
  FocalTech and Synaptics 06cb:010b support" - i.e. Omarchy does carry
  out-of-tree Synaptics ID additions, but not this one.

## Bottom line

*(2026-12-09 update: the "next step" below has since been done — see
[experiment-log.md](experiment-log.md) and [how.md](how.md) for the
working result. The survey above remains accurate for stock/upstream
packages.)*

There is no drop-in package that makes this sensor work today. The ID is known
to the community (Dynabook issue on synaTudor), the hardware is a Synaptics
match-on-chip/UWP-WBDI reader, and the closest working code base is
`synaTudorMiS`. Next step is an experiment: add `06cb:00d4` to that driver and
test enrollment against the Dynabook Windows driver blobs.
