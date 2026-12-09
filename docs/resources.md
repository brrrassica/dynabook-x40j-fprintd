# Resources

## The device

* Linux-hardware.org device page for `06cb:00d4`:
  <https://linux-hardware.org/?id=usb:06cb-00d4>
  ("Synaptics UWP WBDI"; Dynabook Portégé X40-J among the machines)
* Dynabook Portégé X40-J product/spec sheets (fingerprint: Synaptics SecurePad)
* Windows driver: "Synaptics UWP WBDI", INF `synawudfbiousbuwp.inf`,
  hardware ID `USB\VID_06CB&PID_00D4`
  (versions observed in the wild: 6.0.23.1125, 6.1.36.1125)

## The Linux stack

* fprint project: <https://fprint.freedesktop.org/>
* Supported devices: <https://fprint.freedesktop.org/supported-devices.html>
* libfprint: <https://gitlab.freedesktop.org/libfprint/libfprint>
* fprintd: <https://gitlab.freedesktop.org/libfprint/fprintd>
* ArchWiki fprint (install, PAM, troubleshooting, security warning):
  <https://wiki.archlinux.org/title/Fprint>

## Synaptics-specific driver projects

* synaTudor - reverser/relinking project for Tudor sensors:
  <https://github.com/Popax21/synaTudor>
  * issue #53 for this ID:
    <https://github.com/Popax21/synaTudor/issues/53>
* synaTudorMiS - match-in-sensor libfprint prototype:
  <https://github.com/vojtapl/synaTudorMiS>
* synatlsmoc fork of libfprint:
  <https://github.com/vojtapl/libfprint>
* Per-ID write-ups/forks (patterns for adding an ID):
  * `06cb:00da`: <https://github.com/francescomcrtl/synaptics-00da-linux>
  * `06cb:00fd`: <https://github.com/Manasi-ish/synaptics-06cb-00fd-linux>
  * `06cb:00da` (Ubuntu): <https://github.com/Mandi-steph/synaptics-06cb-00da-ubuntu>
  * Kensington Tudor clean-room driver:
    <https://github.com/SShadowS/verimark-linux-driver>

## Reverse engineering background

* Thomas Lambertz, "Reversing a Fingerprint Reader Protocol":
  <https://blog.th0m.as/misc/fingerprint-reversing/>
* synaTudor `rev` branch (protocol notes)
* synaTudorMiS README section "How to reverse-engineer a Windows fingerprint
  driver"

## Packages (Arch/Omarchy)

* `fprintd` (extra), `libfprint` (extra)
* `libfprint-git` (omarchy repo; pinned snapshot with some extra IDs)
* AUR: `libfprint-tod`, `libfprint-tod-git`
* AUR: `libfprint-2-tod1-synatudor-git`
* AUR: `libfprint-vojtapl-synatudormis-git`

## Omarchy

* `omarchy setup security fingerprint`
* `omarchy commands` / `omarchy setup --help`
* Scripts on this system:
  `/usr/bin/omarchy-setup-security-fingerprint`,
  `/usr/bin/omarchy-apply-fingerprint-pam`,
  `/usr/bin/omarchy-hw-fingerprint`
