#!/usr/bin/env bash
# Inspect the fprintd state and whether it can see the Dynabook reader.
# Read-only; safe to run as a normal user.
set -uo pipefail

echo "== packages =="
pacman -Qs 'fprint' || echo "fprintd/libfprint: not installed"

echo
echo "== service =="
systemctl status fprintd --no-pager 2>&1 | head -10 || true

# Exit non-zero when a required command is missing so callers can gate on it (#24).
for cmd in fprintd-list fprintd-enroll fprintd-verify; do
  command -v "$cmd" >/dev/null || { echo "$cmd: missing (install fprintd)"; exit 1; }
done

echo
echo "== devices =="
fprintd-list "${USER:-$(id -un)}" 2>&1 || true

echo
echo "== device properties =="
if busctl --system status net.reactivated.Fprint >/dev/null 2>&1; then
  busctl --system introspect net.reactivated.Fprint \
    /net/reactivated/Fprint/Manager net.reactivated.Fprint.Manager 2>/dev/null || true
  dev=$(busctl --system call net.reactivated.Fprint \
    /net/reactivated/Fprint/Manager net.reactivated.Fprint.Manager \
    GetDefaultDevice 2>/dev/null | sed -n 's/^o "\(.*\)"$/\1/p' || true)
  if [[ -n ${dev:-} ]]; then
    echo "Default device: $dev"
    for prop in name scan-type full-name; do
      busctl --system get-property net.reactivated.Fprint "$dev" \
        net.reactivated.Fprint.Device "$prop" 2>/dev/null || true
    done
  fi
else
  echo "fprintd is not reachable on the system bus (not installed/running)."
fi

echo
echo "== USB reader =="
lsusb | grep -iE '06cb|synaptics' || echo "no Synaptics USB device"

echo
echo "If 'No devices available' appears above, libfprint has no driver for"
echo "06cb:00d4. See docs/driver-options.md."
