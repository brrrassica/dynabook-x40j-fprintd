# Integration with vpasskey-btw

[vpasskey-btw] is the sibling project that turns the laptop into a TPM-backed
virtual FIDO2 passkey authenticator: the browser sees a security key, the keys
live in the TPM, and each use is approved with a **fingerprint scan**.

This document records the compatibility analysis between the two projects and
the integration plan for once the sensor works.

[vpasskey-btw]: https://github.com/brrrassica/vpasskey-btw

## Verdict

**Fully compatible.** `vpasskey-btw` does not care about the sensor model at
all. Its authenticator (`passkey-tpm`, cloned by `install.sh` from the pinned
fork in `versions.env`) consumes only the standard `fprintd` interfaces:

- `fprintd-list`, `fprintd-enroll`, `fprintd-verify` (doctor and docs),
- the `net.reactivated.Fprint` D-Bus API (the broker's `fprintd` module calls
  `fprintd::verify()` and creates a `UvEvidence` only from a real
  `verify-match`),
- optionally the polkit desktop-prompt path when `pam_fprintd.so` is present
  in an `auth` line of `/etc/pam.d/polkit-1` (patch
  `0003-0.2.0-polkit-fingerprint-prompt` checks exactly that; on Omarchy the
  agent then shows the same fingerprint card as `sudo`).

So the deliverable of *this* project — the `synatlsmoc` driver with
`06cb:00d4`, plus a working `fprintd` + PAM setup — is precisely the missing
prerequisite. Nothing in `vpasskey-btw` needs to change.

## Requirements checklist from vpasskey-btw

| Requirement | Provided by | Status |
|---|---|---|
| Fingerprint reader usable by `fprintd` | libfprint `synatlsmoc` + `06cb:00d4` ID | ✅ driver + system integration |
| At least one finger enrolled | `fprintd-enroll` after pairing | ✅ two fingers enrolled, verified |
| `fprintd` system service reachable | planned system integration | ✅ built into `/usr/local`, socket/dbus-activated |
| `pam_fprintd.so` in `/etc/pam.d/polkit-1` (optional, nicer prompt) | `scripts/pam-fingerprint.sh` (covers sudo + polkit) | ✅ applied |
| TPM 2.0 | independent of this project | present on the X40-J |
| Native browser (no snap/flatpak) | user environment | n/a |

## Coupling points to get right during system integration

1. **PAM stack choice.** Configure `pam_fprintd.so` via
   `scripts/pam-fingerprint.sh` for both `sudo` and `polkit-1`. The polkit
   entry is what unlocks vpasskey-btw's desktop fingerprint card instead of
   its notification/terminal fallback. The two projects agree on the same
   files, so a single configuration serves both.
2. **No device-claim conflicts.** `fprintd` serialises device claims, so the
   broker, PAM and `fprintd-verify` can share the sensor; no special udev or
   D-Bus work is needed here.
3. **Order of operations.** Pair + enroll first (this project), then install
   `vpasskey-btw` and run its checks:
   - `./verify.sh --bio` (end-to-end fingerprint check, touches the reader),
   - `./verify.sh --prompt` (selected prompt backend),
   - `./scripts/passkey-doctor.sh` (collects `fprintd-list` output among the
     diagnostics).
4. **Match-in-sensor is transparent.** Templates live inside the sensor
   (SSFS partition); `fprintd` exposes the same claim/verify API regardless,
   so the broker's fingerprint flow is unaffected.

## Risk notes

- Enrollment data lives **inside the sensor**. A sensor wipe (e.g. firmware
  update via the vendor tool, or a future format command) deletes the
  enrollments for *both* projects at once; re-enroll afterwards.
- If Windows Hello is later re-setup on the dual-boot side, the sensor
  re-pairs and the Linux pairing/enrollments are invalidated. The pairing-data
  backup in `captures/host-partition.bin` covers restoring the *Windows* side;
  the Linux side would need re-pairing + re-enrollment.

## Integration checklist (for after pairing + enrollment)

- [x] `./scripts/check-fprintd.sh` clean: device visible, finger enrolled.
- [x] `./scripts/pam-fingerprint.sh --apply` (sudo + polkit stacks).
- [x] `fprintd-verify` succeeds with the enrolled finger.
- [x] Install `vpasskey-btw` (`./install.sh` in its repo) — done
  2026-12-10: `passkey-tpm` 0.1.0-brrr3, broker + agent active, polkit
  prompt backend selected, virtual key at `/dev/hidraw3`.
- [x] `./verify.sh --prompt` reports the polkit/fingerprint backend.
- [ ] `./verify.sh --bio` completes with two scans (user-run; both
  enrolled fingers belong to humans, not the test harness).
- [ ] Register a passkey on webauthn.io and authenticate (browser test,
  user-run).

Installation notes from this machine:

- The installer needs `cargo`; install `rust` first (its INSTALL.md
  claims the toolchain is fetched automatically — it is not).
- The broker `passkey-tpm-uvd.service` is not enabled by the installer;
  `sudo systemctl enable --now passkey-tpm-uvd` avoids the D-Bus
  cold-start on the first passkey request.
- `passkey-doctor.sh`'s `fprintd not found` line is PATH-only: the
  doctor's `have()` check needs the CLIs on PATH; this repo installs
  them into `/usr/local/bin` (see the lock-screen symlink note in
  [use.md](use.md)).
