# Experiment log

## 2026-12-09 - initial inspection (no system changes)

Environment: Omarchy 4.6.0, kernel `7.3.6-15-omarchy`, Dynabook Portégé X40-J.

| Check | Result |
|-------|--------|
| `lsusb` | `06cb:00d4 Synaptics, Inc.` present on bus 003 |
| USB class | `ff/10/ff`, vendor specific, 3 endpoints |
| Kernel driver bound | none (`usbfs` only when claimed) |
| `omarchy-hw-fingerprint` | exit 0 - reader detected |
| `fprintd` / `libfprint` installed | **no** |
| `fprintd.service` | does not exist (not installed) |
| Upstream supported list | `06cb:00d4` absent |
| Linux-hardware probes | all failed for this ID |
| synaTudor issue #53 | open, no comments, ID not implemented |
| synaTudorMiS likely list | `00d4` absent, but untested IDs are explicitly accepted |

Conclusion: hardware is present and visible; no driver exists for it. Nothing
was installed or modified, because installing `fprintd` alone cannot make the
sensor work and PAM changes without an enrolled print would only weaken auth.

## Next experiments (in order)

### 1. Baseline "no devices" confirmation (low risk, needs sudo)

```bash
sudo pacman -S fprintd
fprintd-list "$USER"        # expect: No devices available
journalctl -u fprintd -b
```

Purpose: document the exact failure mode with the stock stack. Reversible:
`sudo pacman -Rns fprintd libfprint`.

### 2. Build synaTudorMiS with `06cb:00d4` (medium risk, proprietary DLLs)

1. Get the Dynabook Windows driver package for `Synaptics UWP WBDI`
   (`synawudfbiousbuwp.inf`, versions seen: 6.0.23.1125, 6.1.36.1125).
2. Clone <https://github.com/vojtapl/synaTudorMiS>.
3. Add `{0x06cb, 0x00d4}` (plus udev rule) next to the other IDs in
   `synatlsmoc.c`.
4. Build against the project's cleaned libfprint + patched fprintd.
5. Test with the raw CLI against a scratch DB before installing anything:
   `sudo ./build/cli/... /tmp/tudor-test.db -P0x00d4` (exact binary name per
   the project README).
6. Only if enrollment works: install the TOD module and configure PAM.

Risks: pairing writes to the sensor; Windows Hello pairing may be invalidated;
the projects warn about bricked sensors. Do this with a Windows recovery plan.

### 3. synaTudor relink fallback

If the MiS driver cannot complete the handshake, build `synaTudor` (`relink`)
with `06cb:00d4` added, using the same Dynabook DLLs, and repeat the CLI test.

### 4. Upstream follow-up

Watch:
* libfprint Synaptics driver changes/MRs
* <https://github.com/Popax21/synaTudor/issues/53>
* synaTudorMiS issues

If the experiment succeeds, post the working patch to issue #53 so other
Dynabook owners can use it.

## Commands used for the captures

```bash
lsusb
lsusb -d 06cb:00d4 -v
udevadm info -q all -n /dev/bus/usb/003/005
omarchy-hw-fingerprint
pacman -Qs fprint
systemctl status fprintd
uname -a
```
