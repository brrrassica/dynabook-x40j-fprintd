# Fingerprint login on the Dynabook X40-J

Touch the **Synaptics SecurePad** fingerprint reader of the Dynabook
Portégé X40-J (`06cb:00d4`) to unlock `sudo`, approve polkit prompts and
unlock the lock screen on Linux — with the password always kept as
fallback. Omarchy/Arch, userspace only: no kernel patches, no
proprietary blobs executed.

This is the fingerprint half of the X40-J biometric setup; the other
half (IR face recognition) is
[dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy),
and [vpasskey-btw](https://github.com/brrrassica/vpasskey-btw) builds
on both to turn the laptop into a TPM-backed FIDO2 passkey whose
prompts are approved by a fingerprint scan. When howdy is installed,
the finger gets a 5-second window first and the camera only engages
after it expires.

**Working on this machine:**

| Ability | Status |
|---|---|
| Sensor recognized by `fprintd` | ✅ |
| Multiple fingers enrolled and verified | ✅ |
| Pairing survives daemon restarts and reboots | ✅ |
| `sudo` with fingerprint (password fallback) | ✅ |
| polkit prompts with fingerprint | ✅ |

**Docs & site:** <https://brrrassica.github.io/dynabook-x40j-fprintd/>

## What you need

- Dynabook Portégé X40-J (any machine with the `06cb:00d4` Synaptics
  Tudor match-in-sensor should work the same; other IDs untested)
- Omarchy or Arch Linux
- **Dual-boot with Windows?** Linux pairing replaces the Windows Hello
  pairing on the sensor (Windows re-pairs on its next boot, which
  orphans Linux enrollments; there is no restore path). Details in the
  [install guide](docs/install.md#read-this-first-dual-boot--windows).

## Install

See **[docs/install.md](docs/install.md)** — build the fork's libfprint
with this USB ID, build a patched fprintd (the persistence patch is
mandatory), enroll with `fprintd-enroll`. Then
**[docs/use.md](docs/use.md)** for daily use: sudo/polkit/lock-screen
wiring and the combined fingerprint + face + password flow.

Under the hood in one page: **[docs/how.md](docs/how.md)**.

## Repository layout

```
docs/        user guide (install, use, how) + research notes
site/        static site (brrrassica.github.io/dynabook-x40j-fprintd)
patches/     the two patches that make it work
scripts/     pam-fingerprint.sh, probe/inspection helpers
tools/       fp-probe: read-only USB protocol probe
captures/    hardware captures (pairing-data binaries gitignored)
reference/   gitignored clones of upstream projects used as sources
```

## Research notes (deep dive)

The reverse-engineering trail, protocol analysis and every experiment
with raw results live in the individual documents — start here:

- [docs/experiment-log.md](docs/experiment-log.md) — the chronological
  hardware log, the primary source
- [docs/hardware.md](docs/hardware.md) — USB descriptors, SecurePad
- [docs/support-status.md](docs/support-status.md) — upstream status of `06cb:00d4`
- [docs/driver-options.md](docs/driver-options.md) — routes considered
- [docs/driver-development-plan.md](docs/driver-development-plan.md) — phased plan
- [docs/vendor-driver.md](docs/vendor-driver.md) — the vendor Windows driver as specification
- [docs/reference-inventory.md](docs/reference-inventory.md) — the synaTudorMiS reference tree
- [docs/fprintd-and-pam.md](docs/fprintd-and-pam.md) — fprintd/PAM internals, Omarchy specifics
- [docs/integration-vpasskey.md](docs/integration-vpasskey.md) — vpasskey-btw passkey integration

Upstream tracking issue for this sensor:
[Popax21/synaTudor#53](https://github.com/Popax21/synaTudor/issues/53).

## Help needed: other sensors

Everything here was developed and verified on exactly one device: the
`06cb:00d4` Synaptics Tudor match-in-sensor in a Dynabook Portégé
X40-J. The `synatlsmoc` driver in libfprint upstream has a device
allow-list, so **other Tudor-family IDs (`06cb:00xx` variants) are
unsupported by default** — but the protocol work suggests many of them
differ only in details, not in kind.

Reports and patches for other sensors are very welcome:

- **Does your ID work already?** Check
  [libfprint's supported devices](https://fprint.freedesktop.org/supported-devices.html)
  first; if your ID is listed, you do not need this repo.
- **Nearby IDs (`06cb:00d3`, `00d5`, `00d7`, `00e0`, …):** run the
  read-only probe and share the output — no driver changes needed:
  ```sh
  make -C tools            # builds fp-probe (needs libusb-1.0 + pkg-config)
  sudo tools/fp-probe --info   # read-only: GET_VERSION / START_INFO / HW_INFO
  ```
  The reply's `version_major/minor`, product id and provision state
  (see [docs/experiment-log.md](docs/experiment-log.md) for how to
  read them) tell us whether your sensor speaks the same firmware
  generation. Attach the output to a
  [new issue](https://github.com/brrrassica/dynabook-x40j-fprintd/issues/new).
- **Trying the driver on your ID** (at your own risk; it is a USB
  sensor, the driver is userspace, and nothing here flashes firmware):
  add your USB ID to the `synatlsmoc` allow-list in
  [`patches/0001-synatlsmoc-add-06cb-00d4.patch`](patches/0001-synatlsmoc-add-06cb-00d4.patch),
  rebuild per [docs/install.md](docs/install.md), and report how far
  PAIR → TLS → enroll → verify gets. A successful pairing backup from
  `captures/` tooling is gold for the next person.
- **Known unknowns** we would love data on: which provision states
  actually pair successfully, whether non-`0x41` product ids need
  different TLS handling, and whether the match-in-sensor template DB
  layout varies across firmware versions.

Never share your pairing secret
(`/var/lib/fprint/0-persistent/...`) or fingerprint images publicly —
the probe output above contains none of those.

## License

[MIT](LICENSE) — patches, scripts, tools and docs. The upstream projects
this work builds on keep their own licenses
(`libfprint`/`fprintd`: LGPL; `synaTudorMiS`: MIT). No vendor binaries
are included or executed; the vendor Windows driver is used only as a
specification reference.

## Security notes

- Fingerprint auth for `sudo`/polkit is convenient but weaker than a
  password: a fingerprint can be replayed by any process that can reach
  the sensor, and PAM `sufficient` entries short-circuit the rest of
  the auth stack (ArchWiki documents this; see CVE-2024-37408). The
  password prompt always remains as fallback — do not make fingerprint
  the only factor.
- A second person's finger enrolled on your account is a full
  credential for your account, including `sudo`.
- Some other projects run the vendor's Windows driver through a Win32
  shim; those are proprietary blobs with known bricking warnings. This
  project does not run any vendor code.
