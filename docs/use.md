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
persists — which the patched fprintd takes care of.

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

- `/etc/pam.d/omarchy-lock-password` — what you type into. The howdy
  project's combined stack lives here (fingerprint 5 s window → face →
  password), so a touch within the window unlocks without a password.
- `/etc/pam.d/omarchy-lock-fingerprint` — the swipe path the shell
  shows when it believes a sensor is present. Created by
  `sudo omarchy-apply-lock`.

**Gotcha on this machine:** `omarchy-apply-lock` probes the hardcoded
path `/usr/bin/fprintd-list` to decide whether fingers are enrolled.
This fork installs the CLIs into `/usr/local/bin`, so the probe failed
and the fingerprint service was never created — the lock screen showed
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
password, then lock again — a fresh lock cycle resets the state.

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

Both biometric lines are `sufficient` — first success wins — so the
camera + emitter never run while the fingerprint window is open. The
5 s window is honored because this fork's `pam_fprintd.c` sets
`MIN_TIMEOUT 1` (upstream clamps `timeout=` at 10). Re-running either
project's installer converges on the same stack.

## Passing fingerprints to other tools

Any tool that speaks standard `fprintd` works — for example
[vpasskey-btw](https://github.com/brrrassica/vpasskey-btw), which turns
this laptop into a TPM-backed virtual FIDO2 passkey, with each use
approved by a fingerprint scan. It needs exactly what this project
provides: a working sensor behind `fprintd`, and `pam_fprintd.so` in
the polkit stack. Readiness check:
`scripts/vpasskey-compat.sh`.
