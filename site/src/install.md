# Install

This guide reproduces the setup running on this machine. One topic at a
time; every step is userspace (libusb + D-Bus), no kernel changes.

## Read this first: dual-boot / Windows

The sensor holds **one pairing at a time**. Pairing from Linux **replaces
the Windows Hello pairing** on the sensor, and enrollments are bound to
the active pairing:

- After a Linux pairing, Windows will re-pair on its next boot, and that
  re-pair orphans all Linux enrollments.
- The Windows pairing data itself cannot be read back from Linux
  (it is DPAPI-wrapped), so it cannot be restored from Linux.
- Plaintext writes to the sensor's storage partition are denied by the
  firmware (tested: status `0x0404`); there is no backup-restore path.

If you dual-boot and care about Windows Hello, decide now: either accept
re-enrolling on both sides when switching, or stop here. On a
Linux-only machine this is a non-issue.

## 1. Build libfprint with the driver

The driver is the `synatlsmoc` (Synaptics Tudor match-in-sensor) driver
from the [`vojtapl/libfprint`](https://github.com/vojtapl/libfprint) fork,
with `06cb:00d4` added to its ID table
([the patch](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/patches/0001-synatlsmoc-add-06cb-00d4.patch)
is one hunk).

```bash
# build deps (Arch)
sudo pacman -S --needed git meson ninja glib2 glib2-devel libusb nss gnutls libgudev

git clone https://github.com/vojtapl/libfprint.git dynabook-libfprint
cd dynabook-libfprint
git apply /path/to/patches/0001-synatlsmoc-add-06cb-00d4.patch   # from this repo

meson setup builddir -Ddrivers=synatlsmoc -Dintrospection=false -Ddoc=false -Dgtk-examples=false
ninja -C builddir
```

Install it system-wide (alongside, not instead of, the distro libfprint):

```bash
sudo meson install -C builddir            # -> /usr/local/lib
echo /usr/local/lib | sudo tee /etc/ld.so.conf.d/10-local-lib.conf
sudo ldconfig
```

No udev rules are needed: libfprint only generates them for SPI devices,
and `fprintd` runs as root and opens the USB node directly.

## 2. Build fprintd with the persistent-data patch

**This patch is mandatory.** `libfprint` hands pairing data to fprintd
via the `fpi-persistent-data` API, but stock fprintd never stores it —
without the patch, every daemon restart re-pairs and silently orphans
every enrolled finger. The patch (243 lines, from `synaTudorMiS`)
saves/loads it under `/var/lib/fprint/0-persistent/`:

```bash
sudo pacman -S --needed fprintd   # pulls polkit etc.; its libfprint stays unused
git clone https://gitlab.freedesktop.org/libfprint/fprintd.git
cd fprintd
git apply /path/to/patches/fprintd-load-store-persistent-data-from-device.patch

meson setup builddir -Dtests=false
ninja -C builddir
sudo meson install -C builddir    # binaries -> /usr/local/{bin,libexec}
```

PAM must find the module from the `/usr/local` install:

```bash
sudo ln -s /usr/local/lib/security/pam_fprintd.so /usr/lib/security/pam_fprintd.so
```

## 3. First contact

```bash
sudo systemctl restart fprintd
fprintd-list "$USER"
# -> "Synaptics Tudor Match-In-Sensor (press)"  means the driver found it
```

First open pairs the sensor (Linux-generated pairing) — done once, then
persisted. Continue with enrollment in [Daily use](use.html).

## Troubleshooting

- **`No devices available`** — the `/usr/local` libfprint isn't being
  picked up: check `ldconfig -p | grep libfprint` and that the ID patch
  applied (build without `-Ddrivers=` narrowing prints all drivers).
- **"Need to pair sensor" after a restart** — the fprintd patch is not
  in the running daemon, or `/var/lib/fprint/0-persistent/` was deleted.
  Note deleting that file orphans existing enrollments.
- **`AlreadyInUse` on claim** — another client (CLI verify, enroll,
  vpasskey) holds the sensor; it auto-releases when that process exits.
- **Sensor state garbage / suspicious behavior** — `systemctl stop
  fprintd`, reboot (hard power cycle resets the sensor), start again.

Deeper state inspection and the protocol tools live in the research
notes: [tools/ and captures/](research.html#the-tools).
