#!/usr/bin/env bash
# Re-collect the hardware captures for the Dynabook X40-J fingerprint reader.
# Read-only: writes only into captures/.
set -euo pipefail

cd "$(dirname "$0")/.."
out=captures
mkdir -p "$out"

vid=06cb
pid=00d4

# Distinguish "tool missing" from "hardware absent" (#31): a missing
# lsusb must not be masked into a false hardware-negative result.
command -v lsusb >/dev/null || { echo "lsusb: missing (install usbutils)" >&2; exit 1; }

if ! dev=$(lsusb -d "$vid:$pid" | head -1); then
  echo "No USB device $vid:$pid found. Is this the right machine?" >&2
  exit 1
fi
echo "Found: $dev"

# /dev/bus/usb/BBB/DDD from lsusb's "Bus 003 Device 005"
read -r bus devnum < <(sed -E 's/^Bus ([0-9]+) Device ([0-9]+).*/\1 \2/' <<<"$dev")
node=$(printf '/dev/bus/usb/%03d/%03d' "$((10#$bus))" "$((10#$devnum))")

{
  echo "# Host: $(hostname)  collected: $(date -Iseconds)"
  uname -a
  echo
  cat /etc/os-release
} > "$out/system.txt"

{
  lsusb
  echo
  echo "## lsusb -d $vid:$pid -v"
  lsusb -d "$vid:$pid" -v 2>&1 || true
} > "$out/lsusb-$vid-$pid.txt"

{
  udevadm info -q all -n "$node" 2>/dev/null || true
  echo
  echo "## Interface driver binding"
  for d in /sys/bus/usb/devices/*/; do
    [[ -r $d/idVendor && $(<"$d/idVendor") == "$vid" ]] || continue
    [[ -r $d/idProduct && $(<"$d/idProduct") == "$pid" ]] || continue
    for i in "$d"*:*; do
      [[ -e $i ]] || continue
      echo "$i -> $(readlink -f "$i/driver" 2>/dev/null || echo '[no driver]')"
    done
  done
} > "$out/udevadm-$vid-$pid.txt"

{
  echo "# fprintd / libfprint state  ($(date -Iseconds))"
  pacman -Qs 'fprint' || echo "fprintd/libfprint: not installed"
  echo
  systemctl status fprintd 2>&1 | head -5 || true
  echo
  if command -v omarchy-hw-fingerprint >/dev/null; then
    if omarchy-hw-fingerprint; then
      echo "omarchy-hw-fingerprint: device detected (exit 0)"
    else
      echo "omarchy-hw-fingerprint: not detected (exit $?)"
    fi
  else
    echo "omarchy-hw-fingerprint: tool not on PATH"
  fi
} > "$out/fprint-state.txt"

echo "Wrote:"
ls -1 "$out"
