# Driver options

The Linux fingerprint stack is layered:

```
application / login / sudo / polkit
        │  PAM
        ▼
pam_fprintd.so
        │  D-Bus (net.reactivated.Fprint)
        ▼
fprintd  ──►  libfprint  ──►  driver (synaptics, goodix, ...)  ──►  USB
```

`fprintd` is not the problem: it is already packaged and works with any driver
`libfprint` provides. The missing piece is a `libfprint` driver for
`06cb:00d4`.

## Option A - upstream libfprint (blocked, zero risk)

Install `fprintd` + `libfprint`, wait for `06cb:00d4` to appear in
<https://fprint.freedesktop.org/supported-devices.html>. Nothing to do except
following libfprint issues/MRs for Synaptics IDs. This is the only option that
needs no proprietary blobs.

## Option B - synaTudor relink (proprietary DLLs, ID not supported yet)

* <https://github.com/Popax21/synaTudor> (branch `relink`)
* Runs Synaptics' Windows driver DLL inside a Win32 shim, exposes a
  `libfprint-tod` module.
* Packages: AUR `libfprint-tod` / `libfprint-tod-git` and
  `libfprint-2-tod1-synatudor-git`.
* `06cb:00d4` support is requested in issue #53 but not implemented. Other
  forks add IDs by patching the device table, udev rule and Win32 stubs.
* Risk: proprietary blob, dual-boot pairing data can be lost, authors warn
  about bricked sensors.

## Option C - synaTudorMiS (best experiment, proprietary DLLs)

* <https://github.com/vojtapl/synaTudorMiS>
* A match-in-sensor driver: the sensor stores and matches templates itself;
  Linux only needs the vendor driver's protocol, not raw fingerprint images.
  That matches this device's bulk + interrupt endpoint layout.
* Packages: AUR `libfprint-vojtapl-synatudormis-git` (plus
  `libfprint-tod`-style dependencies; see the PKGBUILD).
* `00D4` is not in the tested list, but the README says untested UWP-WBDI IDs
  can be added as a VID/PID pair in `synatlsmoc.c`.
* Needs the Windows driver package (Dynabook: `synawudfbiousbuwp.inf`,
  `Synaptics UWP WBDI`, e.g. 6.0.23.1125 or 6.1.36.1125) to extract the DLLs.
* Same pairing/bricking caveats as Option B.

## Option D - the Omarchy shortcut (only after A/B/C)

`omarchy setup security fingerprint` handles installation, enrollment and PAM
in one flow. Use it only once a driver is in place; otherwise it stops at
enrollment. For a manual/headless setup use `scripts/pam-fingerprint.sh`.

## Option E - custom reverse engineering (weeks, highest effort)

The usual path for an unsupported Synaptics MOC device: capture Windows USB
traffic, decompile the WBDI DLL, map the command protocol, write a libfprint
TOD module. Starting points are the `synaTudorMiS` README ("How to
reverse-engineer a Windows fingerprint driver"), Thomas Lambertz' blog post
"Reversing a Fingerprint Reader Protocol", and `synaTudor`'s `rev` branch.

## Recommendation

1. Try Option C first: build `synaTudorMiS` with `06cb:00d4` added and run its
   CLI against a scratch database. It is the only project that already drives
   comparable match-in-sensor Synaptics hardware.
2. If the protocol handshake fails, fall back to Option B (relink) and compare
   with the Dynabook Windows DLL versions.
3. Keep Option A in mind long-term; never make fingerprint the only sudo
   factor.
