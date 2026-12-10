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

## 2026-12-09 - read-only protocol probe (first contact)

Tool: `tools/fp-probe.c` (libusb; source committed, binary gitignored). It
only reads the TLS session status and sends `GET_VERSION` (0x01), a read-only
command. Nothing was written to the sensor.

| Step | Result |
|------|--------|
| vendor control request `0x14` (TLS status), 2 bytes | `00 00` - sensor is **not** in a TLS session |
| `GET_VERSION` (0x01) via bulk OUT `0x01` / IN `0x81` | 38-byte reply, status `0x0000` |
| firmware | **10.1** (`version_major` 10, `version_minor` 1) |
| product id | `0x41` (`A`) |
| `security` | `0xa10f` (bit 0 set = advanced security supported) |
| `interface` | `0x00` (bit 3 clear; v136 Windows would run IPT provisioning) |
| provision state | **3** (provisioned) |
| firmware serial | `9978617c6f95` (differs from the USB iSerial `c716879959f6`) |

Raw reply:

```
00 00 a2 df e6 5e c3 6a 31 00 0a 01 01 41 01 c1
00 00 99 78 61 7c 6f 95 0f a1 00 00 00 00 01 00
00 00 00 00 00 03
```

Interpretation: the device speaks the same command framing as `synaTudorMiS`
(same 2-byte status header, same `GET_VERSION` layout, same control request
`0x14`), and its firmware 10.1 is exactly what `synatlsmoc` accepts. It is
already provisioned and reports advanced security, which is the best case for
the ECC/TLS path. This makes `synaTudorMiS` a much stronger match than the
earlier evidence suggested.

### More read-only info commands

`tools/fp-probe --info` additionally sends `GET_START_INFO` (0x19) and
`HW_INFO_GET` (0xaf, types 0 and 1), all read-only.

| Command | Result |
|---------|--------|
| `GET_START_INFO` | status 0; start type `0x02`, reset type `0x00`, start code `0x10010021`, 13 reset-nvinfo words |
| `HW_INFO_GET` type 0 | status 0, 18 bytes, all fields `0xff` (not populated) |
| `HW_INFO_GET` type 1 | status 0, sbl hash `0xb63deb5f`, status byte `0x01` |

The SBL hash `0xb63deb5f` is the first entry of `SBL_RECOVERY_HASHES` in
`synaTudorMiS/pydrv/tudor/sensor/sensor.py`, i.e. the sensor bootloader is a
known recovery build.

### Vendor driver build

The Windows driver package the owner downloaded
(`Synaptics-FORCED-10x64-Toshiba_6.0.26.1125_00D4-drp.zip`) contains build
**125** (`synaWudfBioUsb125.dll`, 6.0.26.1125, INF `synaWudfBioUsbUwp.inf`
listing only `USB\VID_06CB&PID_00D4`). Details and hashes are in
[vendor-driver.md](vendor-driver.md). The archive was extracted under
`reference/vendor/` and deleted afterwards.

A quick scan of the DLL's sensor public key table found the libfprint
`10.1` key at file offset `0x171976`, with entries for fw `10.1` and `10.2`
(stride `0x103`), so build 125 supports this sensor's firmware generation.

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

### 2026-12-09 - vendor DLL static analysis (control requests)

radare2 + r2ghidra (`aaa`, PE relocs applied) on `synaWudfBioUsb125.dll`:

| Function | Finding |
|----------|---------|
| `fcn.180086090` | command-ID -> name logger; switch over IDs 1..0xae, same IDs as the `synaTudorMiS` enum |
| `fcn.180065690` | vendor-specific control request wrapper (calls WinUsb_ControlTransfer through a vtable) |
| `fcn.180081590` | calls it with `bmRequestType=0xc0, bRequest=0x14, wValue=0` -> TLS session status read |
| `fcn.1800815f0` | calls it with `bmRequestType=0x40, bRequest=0x15` -> vendor write (`REQUEST_DFT_WRITE`) |

The `0x14`/`0x15` requests match `synaTudorMiS/communication.h` and the
`0x14` read the probe sends. The vendor driver loads WinUSB dynamically
(`WINUSB.DLL` + `GetProcAddress`); the transport wrappers are
`palWinUsbBulkWrite`/`palWinUsbBulkRead`/`palWinUsbReadInterruptData`.

### 2026-12-09 - driver build + first sensor open (read-only)

Cloned `vojtapl/libfprint` (the fork that already contains the mature
`synatlsmoc` Tudor driver) and built only that driver:

```
meson setup builddir -Ddrivers=synatlsmoc -Dintrospection=false -Ddoc=false -Dgtk-examples=false
ninja -C builddir
```

`glib2-devel` (for `glib-mkenums`) was the only missing build dependency.

Added `06cb:00d4` to `id_table` in
`libfprint/drivers/synatlsmoc/synatlsmoc.c` (kept as
`patches/0001-synatlsmoc-add-06cb-00d4.patch`). The built library now lists
`06cb:00d4 | Synaptics Tudor Match-In-Sensor`.

To test the open path **without** sending PAIR, `pair()` was temporarily
instrumented to fail (`patches/test-only-disable-pair.patch`). Running
`examples/enroll` as root:

| Step | Result |
|------|--------|
| context probe | `06cb:00d4` claimed by the `synatlsmoc` driver |
| open state 3 | `GET_REMOTE_TLS_STATUS` command finished OK |
| open state 6 | `GET_VERSION` finished OK |
| open state 7 | `Pairing data in persistent storage are NULL` -> `Need to pair sensor` -> guarded failure |

So the sensor is fully recognised and the read-only protocol works through the
real driver. The only remaining step of `open` is PAIR.

### Pairing decision (needs owner approval)

`rev/FINDINGS.md` in the reference driver: a provisioned (state 3) sensor
accepts a fresh PAIR whenever the host has no pairing data, and Windows relies
on this. But re-pairing from Linux **replaces the Windows pairing on the
sensor**. The Windows pairing data cannot be read from Linux (it is
DPAPI-wrapped), so it cannot be backed up first. Whether existing Windows Hello
enrollments survive a re-pair is an open question.

Options:
1. Leave Windows untouched (do not pair). Driver stops at open.
2. Pair from Linux, accepting that Windows Hello must be re-set up afterwards
   (Windows can re-pair). Needed to actually use the fingerprint reader on
   Linux.

### 2026-12-09 - host partition read (backup before pairing)

`tools/fp-probe --storage captures/host-partition.bin` sends only read-only
commands: `STORAGE_INFO_GET` (0x3e) and `STORAGE_PART_READ` (0x40, host
partition = id 2, 0x1000 bytes). The sensor answers them **in plaintext**
(no TLS session is required for these reads).

| Partition | Offset | Size |
|-----------|--------|------|
| 1 | 0x51000000 | 647168 |
| 2 | 0x5109f000 | 4096 |
| 3 | 0x5109e000 | 4096 |

The host partition is a tag/value container: tag 1 (4-byte version), tag 2
(0x550 = 1360 bytes, the Windows pairing data, DPAPI-wrapped), tag 3, then
0xff padding. The full 4096-byte image is saved locally in
`captures/host-partition.bin` (gitignored - it is pairing data).

This is the safety net for pairing: the Windows pairing data can be read out
before a Linux PAIR overwrites it.

### 2026-12-09 - vpasskey-btw compatibility checked, integration scaffolded

Analysed `~/projects/vpasskey-btw` (TPM-backed virtual FIDO2 key approved by
fingerprint). Its authenticator drives only standard `fprintd` interfaces
(`net.reactivated.Fprint` D-Bus verify, plus an optional polkit prompt path
that checks for `pam_fprintd.so` in `/etc/pam.d/polkit-1` auth lines). It is
sensor-agnostic, so this project's deliverable (synatlsmoc + 06cb:00d4 +
fprintd/PAM setup) is exactly its missing prerequisite - no changes needed
there.

- Analysis: `docs/integration-vpasskey.md` (checklist + coupling points).
- Readiness checker: `scripts/vpasskey-compat.sh` (currently reports fprintd
  not installed system-wide, TPM present, vpasskey checkout found).

### 2026-12-09 - restore feasibility (STORAGE_PART_WRITE analysis)

Question: can `captures/host-partition.bin` be written back safely?

**Write primitive** (`pydrv/tudor/sensor/sensor.py:storage_write`):
`STORAGE_PART_WRITE` (0x41), payload `struct.pack("<BBBHII", 0x41, part_id=2,
param=0, 0xFFFF, offset, size)` followed by the raw data; the 6-byte reply
carries the number of bytes written, which pydrv asserts equals `size`.
`host_partition_write` writes the full 4096-byte partition at offset 0 - the
same shape as our container.

**Plaintext writes.** The pydrv `pair` command runs on an *uninitialized*
sensor (no TLS session) and `host_partition_write_pairing_data` is a separate
later command that also runs uninitialized. So the community tool performs
0x41 writes with **no TLS session**, matching our plaintext 0x3e/0x40 reads.
Windows sends 0x41 inside its init flow; the command format has no session
field.

**Container validity.** A byte-exact restore is a container whose sha256
hashes all verify (already confirmed). Windows reads tag 2 with
`getTagFromContainerWithHashes`; a hash mismatch would just mean "no pairing
data" -> re-pair path.

**Failure semantics are benign.** Per `rev/FINDINGS.md`: if the host
partition is absent or hash-invalid, Windows treats it as unpaired data, and
a state-3 sensor accepts a fresh PAIR - Windows re-pairs and rewrites the
partition itself (`BackupPDtoSensor`). A bad restore degrades to Windows'
normal recovery, not to a brick.

**The one thing a restore cannot fix.** PAIR makes the sensor generate a new
TLS identity (new device certificate in the reply). After a Linux PAIR the
old Windows pairing data refers to the retired identity: Windows would fail
the TLS handshake (bad_certificate -> 0xcc) and re-pair automatically. So the
realistic cost of pairing from Linux is "Windows re-pairs / Windows Hello
re-setup", which the backup cannot avoid - it restores the data, not the
sensor identity. Conversely, the write path itself is low risk.

**Remaining uncertainty.** Whether the sensor accepts a plaintext 0x41 has
not been observed on this unit (only reads). The minimal non-destructive test
is a byte-identical rewrite: write `captures/host-partition.bin` back
unchanged, read it back, compare. Same data in, same data out; one extra
flash write cycle is negligible.

### 2026-12-09 - rewrite test result: plaintext writes are DENIED (0x0404)

Owner approved a byte-identical rewrite test. `tools/fp-probe
--restore-test captures/host-partition.bin` (new mode):

1. pre-check: re-read the partition, abort unless it matches the backup
   byte-for-byte;
2. `STORAGE_PART_WRITE` (0x41) with the exact 4096 backup bytes;
3. read back and compare.

Result (two runs, both clean):

- pre-check passed both times (the first denial changed nothing);
- the write was **denied**: the sensor replied with only 2 bytes,
  status `0x0404` = `VCS_RESULT_GEN_OPERATION_DENIED` instead of the
  6-byte status+count reply pydrv expects;
- read-back confirmed the content unchanged.

Conclusions:

- **Reads (0x3e/0x40) are allowed in plaintext; writes (0x41) are
  TLS-gated.** On a provisioned sensor the firmware refuses storage writes
  without a session. Windows also only writes over TLS, so this is consistent
  behaviour, not a fault.
- The restore path can therefore only be exercised **after** a Linux PAIR,
  over the new TLS session - and even then, whether the sensor accepts host
  partition writes from the session is untested.
- Practical meaning of the backup: it is a *data* copy, but the sensor's TLS
  identity changes on PAIR regardless. The realistic Windows-side recovery
  remains Windows' own re-pair flow (state-3 sensors accept a fresh PAIR and
  `BackupPDtoSensor` rewrites the partition). The backup remains useful as a
  reference copy of the old pairing container.

### 2026-12-09 - PAIR approved; fprintd persistence patch located

Owner approved PAIR. The SAFE TEST guard was removed from the reference tree
and `examples/enroll` was run (open -> PAIR -> TLS -> verify sensor
certificate -> enrollment).

Persistence note: libfprint's pairing data is exchanged via the
`fpi-persistent-data` device property, but **nothing persists it except a
patched fprintd** (`fp_device_get/set_persistent_data` have no callers in the
library itself). The fork's README links a patch that lives in the
`synaTudorMiS` repo:
`libfprint/fprintd-load-store-persistent-data-from-device.patch` (243 lines;
fprintd `src/device.c`: load at constructed(), save on dispose and on
`notify::fpi-persistent-data`). Copied to
`patches/fprintd-load-store-persistent-data-from-device.patch`.

Without that patch every fprintd restart re-pairs (the sensor accepts a fresh
PAIR each time), which is wasteful at best and may invalidate sensor-side
enrollments tied to the old pairing. The patched fprintd is required for the
system integration phase.

### 2026-12-09 - PAIR + TLS + enrollment succeeded on hardware

With the owner-approved PAIR (guard removed, rebuilt), `examples/enroll`
(right index) completed end-to-end:

| Step | Result |
|------|--------|
| Open state 7 (`OPEN_SEND_PAIR`) | Cmd completed - sensor accepted a fresh PAIR |
| states 8/9 (sensor certificate) | verified against the built-in fw-10.1 key |
| states 10/11 (TLS establish) | handshake succeeded |
| state 12 (save pairing data) | in-memory only (examples do not persist) |
| enroll | 10 scans accepted; `Print for finger FP_FINGER_RIGHT_INDEX enrolled`; exit 0 |

The old Windows pairing is now replaced by a Linux-generated pairing. The
sensor-side host partition still holds the stale Windows container (writes
are TLS-gated); per FINDINGS Windows will re-pair on its next boot.

Next question under test: does the enrollment survive a re-pair? The verify
example re-opens (re-pairs, since examples never persist pairing data) and
matches against the just-enrolled finger. Outcome decides how urgently the
fprintd persistent-data patch (`patches/fprintd-load-store-persistent-data-from-device.patch`)
is needed.

### 2026-12-09 - enrollments are bound to the pairing (verify experiment)

`examples/verify` (right index) re-opened the sensor: no persistent data ->
"Need to pair sensor" -> fresh PAIR -> TLS -> open completed. The List action
(`DB2_GET_OBJ_LIST`, templates) returned an empty set in ~25 ms and the
example exited 1: **the print enrolled under the previous pairing is not
visible after a re-pair.**

Consequences:

- Sensor DB objects are keyed to the active pairing. Re-pairing orphans
  enrollments made earlier.
- Therefore **pairing data persistence is mandatory** for real use: fprintd
  must load/store it via the `fpi-persistent-data` API, i.e. the
  `patches/fprintd-load-store-persistent-data-from-device.patch` must be
  applied to fprintd. Without it every fprintd restart orphans all
  enrollments.
- The current sensor state: a fresh Linux pairing with one orphaned template
  from the enroll run's pairing. Harmless for now; the SSFS partition is
  647 KB and one template is tiny. `examples/clear-storage` can tidy it
  before the final enrollment under the persistent pairing.

Plan: system integration - install the fork's libfprint (with the 00d4 ID),
build+patch fprintd with the persistent-data patch, udev rules, PAM, then
enroll via fprintd once (under the persisted pairing).

### 2026-12-09 - system integration: libfprint + patched fprintd installed

- The fork's `meson install` puts libfprint in `/usr/local/lib`
  (libfprint-2.so.2, headers, .pc). Arch's ld cache doesn't include
  /usr/local/lib by default; added `/etc/ld.so.conf.d/10-local-lib.conf`.
- udev rules: the generated `70-libfprint-2.rules` is empty for this driver -
  libfprint only emits udev rules for SPI (`FP_DEVICE_TYPE_UDEV`) devices.
  USB devices need none; fprintd runs as root and opens the usbfs node
  (`root:root 0660`) directly. The fprintd unit's `DeviceAllow=char-usb_device rw`
  covers it.
- fprintd cloned at `reference/fprintd` (HEAD ad7cebc, 2026-12-03, min
  libfprint 1.94.9 = our version). The persistent-data patch applies cleanly
  (`git apply` - device.c, file_storage.c/h, main.c, storage.h).
- Built with `-Dtests=false`, installed (prefix /usr/local; D-Bus policy and
  service land in /usr/share/dbus-1, unit in /usr/lib/systemd/system, polkit
  action in /usr/share/polkit-1/actions). `pam_fprintd.so` symlinked from
  /usr/local/lib/security to /usr/lib/security (PAM's module path on Arch).
- Persistent-data storage location (patched file_storage.c):
  `/var/lib/fprint/<persistent-data-dir>/<driver>/<device_id>`, 0600, atomic
  write, saved on dispose + on `fpi-persistent-data` notify, loaded at
  constructed().

### 2026-12-09 - fprintd enrollment; persistence verified end-to-end

- `fprintd-enroll -f right-index-finger geralt` completed (exit 0). The
  daemon paired (no persistent data existed yet) and the patched fprintd
  **saved the pairing** to `/var/lib/fprint/0-persistent/synatlsmoc/0`
  (1082 B, 0600) via the `fpi-persistent-data` notify hook. Print record:
  `/var/lib/fprint/geralt/synatlsmoc/0/7` (finger 7 = right index).
- Daemon restart test: after `systemctl restart fprintd`, the next open
  showed **no "Need to pair sensor"** - the persisted pairing loaded and the
  session went straight to TLS. Persistence works across daemon restarts.
- Second enrollment for another person (left index, finger 2) under the same
  account ran with **no re-pair**: persistent-data file unchanged (same
  timestamp), and both prints coexist in the sensor DB:
  `/var/lib/fprint/geralt/synatlsmoc/0/{2,7}` (176 B each).
  Enrollments are additive as long as the pairing persists.
- fprintd's ListEnrolledFingers reads only the file store (never opens the
  sensor); device-side listing happens on verify/identify.

### 2026-12-09 - both prints verified through system fprintd

- Right index: verify-match (twice, journal `FP1-20261209-7-9529EAF8-geralt`).
- Left index (enrolled for another family member on geralt's account): first
  template never matched (3x verify-no-match) - enrollment had many
  retry-scan pushes, quality was poor. Re-enroll (`fprintd-enroll` needs
  `printf 'y\n' |` to confirm overwrite) completed with far fewer retries and
  then verified: `matched finger left-index-finger`.
- Operational notes:
  - fprintd-enroll prompts y/N when the finger already has a print; piping
    `y` is required for scripts.
  - Only one client can claim the device at a time (AlreadyInUse otherwise);
    a CLI verify that exits auto-releases via disconnect.
  - no-match on verify can mean wrong finger touched (e.g. an unenrolled
    finger of the same hand) - always confirm which finger was used before
    blaming the template.

### 2026-12-09 - PAM applied (sudo + polkit)

`scripts/pam-fingerprint.sh --apply`:

- `/etc/pam.d/sudo` already had `auth sufficient pam_fprintd.so max-tries=1
  timeout=5` + howdy lines (from October, inert until fprintd existed);
  left as-is.
- `/etc/pam.d/polkit-1` did not exist (polkit ships /usr/lib/pam.d/polkit-1);
  the script copied it to /etc/pam.d and prepended the same pam_fprintd line.
  This is the entry vpasskey-btw's polkit prompt path needs.
- Module resolves via /usr/lib/security/pam_fprintd.so ->
  /usr/local/lib/security/pam_fprintd.so (symlink).
- Backups: /etc/pam.d/sudo.bak.20261209-143824,
  /etc/pam.d/polkit-1.bak.1796813105.

### 2026-12-10 - Lock-screen reliability: two failure modes found and fixed

**Symptoms:** fingerprint on the lock screen sometimes failed to trigger
at all, sometimes worked. Journal forensics over 08:22-09:16 showed two
distinct modes.

**Mode 1 - 30 s claim storm (08:22-08:26).** After `omarchy-apply-lock`
ran at 08:22:02, the lock shell's PAM sessions collided with their own
stuck claims: `pam_fprintd.so` without `timeout=` holds a no-touch scan
window for the 30 s default (DEFAULT_TIMEOUT in pam_fprintd.c), the lock
shell aborts a silent attempt at 20 s (`REACH_TIMEOUT_MS`) and backs off
exponentially to 40 s, so its next claim hits `AlreadyInUse` against its
own 30 s session. After 3 unreached attempts the shell latches
`fingerprint-unavailable: streak=3` (08:24:01) and stops arming scans -
"fingerprint fails to trigger entirely". It recovered on the first
prompted session (08:37, `fingerprint-recovered: streak=6`).

**Mode 2 - false rejects (09:10-09:11).** Opposite failure: everything
reached the sensor, 3 real `verify-no-match` on a presented finger
(09:10:39, 09:11:06, 09:11:10), then match at 09:11:23. Template quality:
quick/sloppy lock-screen contact vs the careful enrollment touches.
Windows runs an image-quality gate plus post-match template update
(rev/FINDINGS.md 2026-10-14); the libfprint driver does neither.

**Fixes applied:**

- Lock PAM: `/etc/pam.d/omarchy-lock-fingerprint` ->
  `auth required pam_fprintd.so max-tries=3 timeout=5` (backup kept).
  Semantics verified in pam_fprintd.c: `timeout=` bounds each scan
  window (a no-touch timeout ends the conversation), `max-tries` counts
  scan attempts within one conversation (only real no-matches retry,
  without re-claiming). 5 s << 20 s reach-abort ends the storm mode.
- Right index re-enrolled (11 stages, a few retry-scan pushes, completed
  cleanly). Fresh template: `scripts/verify-reliability.sh 10` = **10/10
  matched** (avg ~3 s, every round a fresh claim/release), then two
  lock/unlock cycles both matched on the shell's identify path with zero
  cancelled claims and no unavailable streaks.

**Enrollment gotchas hit along the way (all reproducible, all worth
knowing):**

- Polkit denies `net.reactivated.fprint.device.enroll` while the session
  is locked - the agent cannot prompt. Enroll only from the active,
  unlocked session; or run the CLI under sudo (root bypasses polkit).
- A sudo-launched `fprintd-enroll` fires sudo's own PAM first
  (`sufficient pam_fprintd.so max-tries=1 timeout=5`): its 5 s verify
  claims the sensor and can race the enrollment claim -> AlreadyInUse.
  Enrolling as the plain user avoids the collision entirely.
- The sensor arms a 60 s window per enroll stage; no touch inside it ->
  SSM "transfer timed out" -> CLI `enroll-unknown-error`. With
  communication lag, a background re-arm loop beats one-shot attempts.
- **Firmware wedge:** after many cancelled/time-out cycles the sensor
  stopped detecting touch entirely (no LED, `Finger present` never fires,
  USB resetting every ~63 s from the driver's timeout handling; unbind/
  rebind did NOT clear it). A full reboot power-cycled it back. Suspend/
  resume clears the milder wedged-claim form; the hard wedge needed the
  reboot.

**Open item:** re-running `omarchy-apply-lock` rewrites
`omarchy-lock-fingerprint` with a bare `pam_fprintd.so` line and reverts
the tuned parameters - re-apply after any re-run.
