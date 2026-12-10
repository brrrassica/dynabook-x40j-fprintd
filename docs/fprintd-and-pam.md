# fprintd, PAM, login and sudo

## Components

* `fprintd` - system D-Bus service (`net.reactivated.Fprint`), owns the reader.
* `pam_fprintd.so` - PAM module that talks to fprintd.
* `fprintd-enroll`, `fprintd-verify`, `fprintd-list`, `fprintd-delete` - CLI.
* Templates are stored under `/var/lib/fprint/`.

On Arch/Omarchy:

```bash
sudo pacman -S fprintd          # pulls libfprint
sudo systemctl status fprintd   # socket/dbus activated; usually no need to enable
fprintd-list "$USER"           # should show a device if the driver works
```

`libfprint` must support the reader. With `06cb:00d4` unsupported you get:

```
$ fprintd-list "$USER"
No devices available
```

That is a driver problem, not an fprintd problem - see
[driver-options.md](driver-options.md).

## Enroll and verify

```bash
fprintd-enroll                 # right index finger by default
fprintd-enroll -f left-index-finger
fprintd-verify
fprintd-delete "$USER"
```

A polkit authentication agent must be running for a normal user to enroll.
As root: `sudo fprintd-enroll "$USER"` (pass the user name, not root, unless you
really want the template tied to root).

## PAM configuration

### The combined stack on this laptop (fingerprint + face + password)

This machine runs both biometrics: the fingerprint reader (this repo)
and the IR camera face check
([dynabook-x40j-howdy](https://github.com/brrrassica/dynabook-x40j-howdy)).
The howdy installer owns the combined stack in `/etc/pam.d/sudo` and
`/etc/pam.d/omarchy-lock-password`; the decided authentication flow:

```text
1. fingerprint   pam_fprintd.so max-tries=1 timeout=5
                 ├─ touch within 5 s → authenticated, camera never engages
                 └─ window expires without a match → fall through
2. IR face check howdy's pam.py (emitter strobes, camera streams while scanning)
                 ├─ face matched → authenticated
                 └─ no match / timeout / no camera → fall through
3. password      always available as the last resort
```

All biometric lines are `sufficient`: the first success wins and skips
the rest. The 5 s window works because this fork's `pam_fprintd.c`
sets `MIN_TIMEOUT 1` (upstream clamps `timeout=` at 10). Both
installers insert/normalize the same lines, so re-running either
converges on this stack.

`scripts/pam-fingerprint.sh` inserts/normalizes its line to match; run
it after (re-)running the howdy installer if it ever falls out of sync.

### sudo

`/etc/pam.d/sudo`, at the top of the `auth` section (below the header):

```
auth      sufficient      pam_fprintd.so max-tries=1 timeout=5
```

`sufficient` means: if the fingerprint matches, skip the rest (the
camera never engages); if it fails or the 5-second window expires,
continue to the next auth module (howdy, then password).

### polkit

`/etc/pam.d/polkit-1`, same line at the top of the `auth` stack.

### Login (console/greeter)

For a console login put it at the top of `/etc/pam.d/system-local-login`:

```
auth      sufficient  pam_fprintd.so
auth      include     system-login
```

For display managers edit `gdm`, `sddm`, `lightdm`, ... SDDM needs the password
form submitted (press Enter with an empty field) before it starts the
fingerprint conversation. Omarchy uses its own lock screen, configured by
`omarchy-apply-lock`.

### Password fallback in graphical prompts

If a greeter cannot accept an empty password to trigger fingerprint, add a
password-first line:

```
auth      sufficient  pam_unix.so try_first_pass likeauth nullok
auth      sufficient  pam_fprintd.so
```

## Omarchy specifics

* `omarchy setup security fingerprint` - full-screen panel; installs
  `libfprint-git` + `fprintd`, enrolls, verifies, then configures PAM + lock.
* `omarchy-apply-fingerprint-pam` - inserts, in `/etc/pam.d/sudo` and
  `/etc/pam.d/polkit-1`:
  ```
  auth      [success=1 default=ignore] pam_exec.so quiet /usr/bin/omarchy-hw-laptop-closed
  auth      sufficient pam_fprintd.so
  ```
  The `pam_exec` gate skips fingerprint when the lid is closed (reader
  unreachable), avoiding a timeout before the password prompt.
* `omarchy-apply-lock` - writes the lock-screen fingerprint PAM file
  (`/etc/pam.d/omarchy-lock-fingerprint`).
* `omarchy-hw-fingerprint` - sysfs-based presence check (returns 0 here).

## Security caveat

Fingerprint-only auth for `sudo`/polkit can be abused by a background process
that drives the sensor or replays a captured fingerprint conversation
(CVE-2024-37408 discussion; ArchWiki warns explicitly). Recommended posture:
keep the password prompt as a fallback, do not use `pam_fprintd` as the only
`auth` line, and consider limiting it to lock screen/login rather than sudo.

The combined stack with howdy follows this posture: both biometrics are
`sufficient` (first success wins) and the password line always remains as
the last resort. See the flow diagram under
[PAM configuration](#the-combined-stack-on-this-laptop-fingerprint--face--password).

## Debugging

```bash
# fprintd in the foreground with full logging
sudo systemctl stop fprintd
sudo G_MESSAGES_DEBUG=all /usr/local/libexec/fprintd -t

# in another terminal
fprintd-list "$USER"
fprintd-enroll
```

Also check `journalctl -u fprintd -b` and `dmesg | grep -i usb` for the device.
