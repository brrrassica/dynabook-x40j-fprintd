# Hardware

## Machine

* Model: Dynabook Portégé X40-J (`X40-J`, sold as `X40J`)
* Platform: Intel Tiger Lake (i7-1185G7 class), Omarchy 4.6.0 / Arch-based
* Fingerprint hardware (Dynabook spec): **Synaptics SecurePad**
  (the touchpad has an integrated optical fingerprint sensor)
* Also present: IR camera for Windows Hello face recognition

## Fingerprint sensor

| Field | Value |
|-------|-------|
| USB ID | `06cb:00d4` |
| Vendor | Synaptics, Inc. |
| Windows driver | `Synaptics UWP WBDI` (`synawudfbiousbuwp.inf`) |
| Class / subclass / protocol | `ff / 00 / 00` (vendor specific) |
| bcdDevice | `0.00` |
| Serial | `c716879959f6` |
| Endpoints | EP1 OUT bulk 64 B, EP1 IN bulk 64 B, EP3 IN interrupt 8 B |
| Kernel driver | none |
| String descriptors | none (iManufacturer = iProduct = 0) |

The absence of a kernel driver is expected: `libfprint` talks to fingerprint
readers directly from userspace via libusb. When `fprintd` opens the device you
will see an interface bound to `usbfs` for the lifetime of the claim.

## How to re-read it

```bash
lsusb | grep 06cb
lsusb -d 06cb:00d4 -v        # run as root for full string descriptors
udevadm info -q all -n /dev/bus/usb/003/005
for i in /sys/bus/usb/devices/3-7/3-7:*; do
  echo "$i -> $(readlink -f "$i/driver" 2>/dev/null || echo none)"
done
```

Note that the bus/device numbers change between boots; find the current one
with `lsusb` or by matching `idVendor`/`idProduct` under
`/sys/bus/usb/devices/*/`.

## What the descriptors tell us

* Vendor-specific class with bulk + interrupt endpoints: a match-on-chip (MOC)
  style sensor, not a raw-image-only sensor.
* No product string, firmware version `0.00`: the device keeps its identity
  behind the vendor protocol.
* Same USB ID appears across many Dynabook models (Portégé X40-J, X30W-J,
  X30L-J, X50-G, Tecra A50-J, ...), so the same driver would serve a whole
  Dynabook family.
* The Windows INF is the `...Uwp` (UWP/WBDI) variant, the same family the
  `synaTudorMiS` project targets for other Synaptics match-in-sensor readers.

## Captures

Raw outputs are in [`../captures/`](../captures/):

* `lsusb-06cb-00d4.txt`
* `udevadm-06cb-00d4.txt`
* `system.txt`
* `fprint-state.txt`
