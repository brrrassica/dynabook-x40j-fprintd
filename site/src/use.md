# Daily use

Everything after install: enroll fingers, make `sudo` and the lock
screen fingerprint-aware, and how the combined flow with the IR camera
works.

## Enroll a finger

```bash
fprintd-enroll -f right-index-finger "$USER"
```

- Scan **flat, centered, full-pad contact**, hold ~1 s, lift fully
  between touches, shift position slightly on later touches. Retries
  (`enroll-retry-scan`) just mean the sensor wants cleaner contact.
- To replace an existing print for the same finger, confirm the prompt:
  `printf 'y\n' | fprintd-enroll -f left-index-finger "$USER"`
- List what's enrolled: `fprintd-list "$USER"`; remove:
  `fprintd-delete -f <finger> "$USER"`.

Enrollments are additive: a second finger (or a second person's finger
on your account) does **not** disturb the first, as long as the pairing
persists, which the patched fprintd takes care of.

> A second person's finger enrolled on your account is a full
> credential **for your account**, including `sudo`. If that's not
> wanted, create a separate account and enroll there.

## Fingerprint for sudo and polkit

`scripts/pam-fingerprint.sh` (from this repo) prepends one `sufficient`
line to the PAM stacks:

```bash
./scripts/pam-fingerprint.sh            # dry run: shows the diff
sudo ./scripts/pam-fingerprint.sh --apply
```

Resulting order in `/etc/pam.d/sudo` and `/etc/pam.d/polkit-1`:

```
auth  sufficient  pam_fprintd.so max-tries=1 timeout=5
auth  …           (howdy / system-auth / password)
```

- Touch within the **5 s window** → authenticated; password never asked.
- Skip it or a bad touch → normal password prompt (or face check, if
  howdy is installed). `sufficient` can never lock you out.
- Every modified PAM file gets a timestamped backup.
- On Arch, polkit ships its stack in `/usr/lib/pam.d/polkit-1`; the
  script materializes it into `/etc/pam.d/` first (PAM reads that
  first) and prepends the line there.

Test: `sudo -k; sudo true` → touch. Note `sudo` caches credentials for
a few minutes; `sudo -k` forces a fresh prompt.

## Lock screen

The Omarchy lock shell uses **two separate PAM services**:

- `/etc/pam.d/omarchy-lock-password`: what you type into. The howdy
  project's combined stack lives here (fingerprint 5 s window → face →
  password), so a touch within the window unlocks without a password.
- `/etc/pam.d/omarchy-lock-fingerprint`: the swipe path the shell
  shows when it believes a sensor is present. Created by
  `sudo omarchy-apply-lock`.

**Gotcha on this machine:** `omarchy-apply-lock` probes the hardcoded
path `/usr/bin/fprintd-list` to decide whether fingers are enrolled.
This fork installs the CLIs into `/usr/local/bin`, so the probe failed
and the fingerprint service was never created; the lock screen showed
no fingerprint option at all. Fix (safe while the pacman `fprintd`
package is not installed, so the names are unowned):

```sh
for b in fprintd-list fprintd-enroll fprintd-verify fprintd-delete; do
  sudo ln -sfn /usr/local/bin/$b /usr/bin/$b
done
sudo omarchy-apply-lock
```

This also installs the suspend-resume hook
(`/usr/lib/systemd/system-sleep/fprintd-resume`) and the fprintd
stop-timeout drop-in, which keep the sensor working after sleep.

If the lock screen ever says **"Fingerprint sensor unavailable"**, it
is a latched backoff state in the shell, not a broken sensor: the
shell escalates after 3 attempts that never reached the reader (device
busy / claimed elsewhere) and stops retrying. Unlock with face or
password, then lock again; a fresh lock cycle resets the state.

## Lock-screen reliability

Tuned on 2026-12-10 after two real failure modes showed up in the
journal (details in the
[experiment log](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/experiment-log.md)):

1. **Stuck 30-second claims.** With a bare `pam_fprintd.so` line, a
   scan window where nobody touches holds the sensor for the 30 s
   default. The lock shell aborts a silent attempt after 20 s and
   backs off (up to 40 s), so its next claim hits
   `AlreadyInUse` against the shell's own stuck session. After 3 of
   those, the indicator latches "unavailable" and fingerprint stops
   triggering entirely until a fresh lock cycle.
2. **False rejects.** A poor-quality template real-rejects quick or
   sloppy touches (the sensor saw the finger and said no-match), and
   3 misses in a row feel like "fingerprint randomly doesn't work".

Both are fixed:

- `/etc/pam.d/omarchy-lock-fingerprint` now uses
  `auth required pam_fprintd.so max-tries=3 timeout=5`: each scan
  window is 5 s (well under the shell's 20 s abort), and a real
  no-match gets up to 3 touches per unlock attempt without re-claiming
  the device. Password fallback still appears ~6 s after the last
  scan.
- The right index was re-enrolled (flat, centered, full-pad touches,
  shifting position across the 11 stages). After the fresh template:
  **10/10 matches** in `scripts/verify-reliability.sh 10`, and clean
  lock/unlock cycles in the journal: no cancelled claims, no
  unavailable streaks.

Three cautions:

- Re-running `sudo omarchy-apply-lock` rewrites the fingerprint PAM
  file with a bare `pam_fprintd.so` line and undoes the tuned
  parameters, so re-apply the `max-tries=3 timeout=5` line afterwards.
- Enrollment claims the sensor too: a `fprintd-enroll` run through
  `sudo` first fires sudo's own 5 s fingerprint verify, which can
  collide with the enrollment claim (`AlreadyInUse`). Run
  `fprintd-enroll` as your own user instead; the active session is
  authorized via polkit. Note the sensor arms a 60 s window per stage
  and the enroll CLI reports `enroll-unknown-error` (a timeout) if no
  touch lands in it.
- If the sensor ever stops reacting entirely (no LED, no touch
  detection even in a fresh verify), its firmware is wedged, and a
  reboot power-cycles it. Suspend/resume usually clears the milder
  wedged-claim form (that's what the resume hook is for).

## The combined flow (fingerprint + face + password)

With [dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy)
installed, the decided flow is:

```text
1. fingerprint   reader gets a 5 s window (max-tries=1)
                 ├─ touch within 5 s → authenticated, camera never engages
                 └─ window expires without a match → fall through
2. IR face check howdy's pam.py (emitter strobes, camera streams while scanning)
                 ├─ face matched → authenticated
                 └─ no match / timeout / no camera → fall through
3. password      always available as the last resort
```

Both biometric lines are `sufficient`, so first success wins and the
camera + emitter never run while the fingerprint window is open. The
5 s window is honored because this fork's `pam_fprintd.c` sets
`MIN_TIMEOUT 1` (upstream clamps `timeout=` at 10). Re-running either
project's installer converges on the same stack.

## Passing fingerprints to other tools

Any tool that speaks standard `fprintd` works. For example,
[vpasskey-btw](https://github.com/brrrassica/vpasskey-btw), which turns
this laptop into a TPM-backed virtual FIDO2 passkey, with each use
approved by a fingerprint scan. It needs exactly what this project
provides: a working sensor behind `fprintd`, and `pam_fprintd.so` in
the polkit stack. Readiness check:
`scripts/vpasskey-compat.sh`.
