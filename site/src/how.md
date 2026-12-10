# How it works

One page on the machinery — the stack, the sensor, and why two pieces
had to be patched. Deep protocol detail and the full experiment trail
are in the [research notes](research.html).

## The stack

```text
sudo / polkit / lock screen
        │  PAM
        ▼
pam_fprintd.so
        │  D-Bus (net.reactivated.Fprint)
        ▼
fprintd (patched)  ──►  libfprint (fork)  ──►  synatlsmoc driver  ──►  USB 06cb:00d4
```

Everything is userspace. The sensor has **no kernel driver** — it's a
vendor-specific USB device (bulk OUT/IN + interrupt IN), claimed
directly by `libfprint` through libusb when `fprintd` opens it.

## The sensor

| Field | Value |
|---|---|
| USB ID | `06cb:00d4` (Synaptics) |
| Marketing name | Synaptics SecurePad — fingerprint reader integrated in the glass touchpad |
| Windows driver family | `Synaptics UWP WBDI` (`synawudfbiousbuwp.inf`) |
| SoC family | Synaptics **Tudor** match-in-sensor (firmware 10.1) |
| Security model | host↔sensor **ECC/TLS** session; everything sensitive happens **on the sensor** |

"Match-in-sensor" means fingers are enrolled into and matched against
templates stored **inside the sensor** — the host never sees fingerprint
images. The host's job is to authenticate (pair, establish TLS) and
relay commands.

## The two patches

**1. `0001-synatlsmoc-add-06cb-00d4.patch`** (libfprint). The fork's
`synatlsmoc` driver already implements the Tudor protocol this sensor
speaks — the vendor Windows DLL was verified to use the same control
requests (`0x14` TLS status, `0x15` DFT write), command framing and
firmware gates. The patch adds the USB ID to the driver's ID table; the
sensor reports firmware 10.1, exactly what the driver accepts.

**2. `fprintd-load-store-persistent-data-from-device.patch`** (fprintd).
Pairing data is exchanged with libfprint via the `fpi-persistent-data`
API — but stock fprintd never persists it, so every daemon restart
would re-pair. And re-pairing **orphans all enrollments**: sensor-side
templates are keyed to the active pairing (verified experimentally).
The patch makes fprintd load the pairing at startup and save it on
change, to `/var/lib/fprint/0-persistent/synatlsmoc/0` (0600).

With both in place: pair once (first open after install), enroll, and
the pairing + templates survive daemon restarts and reboots.

## What pairing means (and the Windows caveat)

The sensor keeps **one** host pairing in its storage partition. A fresh
Linux PAIR replaces the Windows Hello pairing, and Windows will re-pair
on its next boot — which orphans the Linux enrollments. Plaintext
writes back to the sensor storage are denied by firmware (tested), so
there is no restore path from Linux. Dual-boot users re-enroll after
switching OSes; see [Install → dual-boot](install.html#read-this-first-dual-boot-windows).

## Why not the other routes?

Evaluated before building this (details in the research notes):

- **Upstream libfprint** — has its own Synaptics drivers, but `00d4` is
  not in the supported list; `fprintd` reports `No devices available`.
- **python-validity / OpenSTKe / bing-kernel-drivers style shims** —
  run the *vendor Windows driver* through a Win32 shim: proprietary
  blobs, authors warn about bricked sensors; wrong SoC family here.
- **Waiting upstream** — issue
  [Popax21/synaTudor#53](https://github.com/Popax21/synaTudor/issues/53)
  tracks exactly this ID (Dynabook), still open; `synaTudorMiS` is the
  mature implementation of the same protocol, so extending it was the
  shortest verified path.

## Companion project

[dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy)
drives the Windows Hello IR camera for face recognition and owns the
combined PAM stack. This project inserts the fingerprint line; the two
installers are designed to converge. See the flow diagram in
[Daily use](use.html#the-combined-flow-fingerprint--face--password).
