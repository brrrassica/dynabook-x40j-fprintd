#!/usr/bin/env bash
# Add (or remove) pam_fprintd for sudo and polkit, with backups.
#
#   ./scripts/pam-fingerprint.sh            # dry run
#   sudo ./scripts/pam-fingerprint.sh --apply
#   sudo ./scripts/pam-fingerprint.sh --remove
#
# Keep a root shell open while testing PAM changes: a broken stack can lock
# you out of sudo.
set -euo pipefail

line='auth      sufficient      pam_fprintd.so max-tries=1 timeout=5'
howdy_re='howdy/pam\.py'
files=(/etc/pam.d/sudo /etc/pam.d/polkit-1)
mode=dry-run

case ${1:-} in
  --apply)  mode=apply ;;
  --remove) mode=remove ;;
  "")       ;;
  *) echo "usage: $0 [--apply|--remove]" >&2; exit 2 ;;
esac

if [[ $mode != dry-run && $EUID -ne 0 ]]; then
  echo "Run with sudo for --apply/--remove." >&2
  exit 1
fi

if ! pacman -Q fprintd >/dev/null 2>&1; then
  echo "warning: fprintd is not installed" >&2
fi

# Arch ships polkit's PAM stack in /usr/lib/pam.d/polkit-1 (package-owned).
# PAM reads /etc/pam.d first, so materialize it there before prepending.
polkit_file=/etc/pam.d/polkit-1
if [[ $mode != dry-run && ! -e $polkit_file && -e /usr/lib/pam.d/polkit-1 ]]; then
  mkdir -p /etc/pam.d
  cp -a /usr/lib/pam.d/polkit-1 "$polkit_file"
  echo "copied /usr/lib/pam.d/polkit-1 -> $polkit_file (PAM reads /etc/pam.d first)"
fi

for f in "${files[@]}"; do
  # In dry-run, preview polkit against its packaged stack when /etc/pam.d
  # does not have it yet: --apply would copy it into place first, so the
  # preview must show that copy (and the insert against the copy), not skip.
  preview=$f
  if [[ $mode == dry-run && $f == "$polkit_file" && ! -e $f && -e /usr/lib/pam.d/polkit-1 ]]; then
    echo "would copy /usr/lib/pam.d/polkit-1 -> $f (PAM reads /etc/pam.d first)"
    preview=/usr/lib/pam.d/polkit-1
  fi
  [[ -e $preview ]] || { echo "skip: $f does not exist"; continue; }

  if [[ $mode == remove ]]; then
    if grep -q 'pam_fprintd\.so' "$f"; then
      cp -a "$f" "$f.bak.$(date +%s)"
      sed -i '/pam_fprintd\.so/d' "$f"
      echo "removed pam_fprintd from $f"
    else
      echo "nothing to remove in $f"
    fi
    continue
  fi

  if [[ $mode == dry-run ]]; then
    echo "== $f (dry run) =="
    if grep -q 'pam_fprintd\.so' "$preview"; then
      grep 'pam_fprintd\.so' "$preview" | sed 's/^/  current: /'
    else
      echo "  would insert above the howdy line (or after the header): $line"
    fi
    continue
  fi

  if grep -q 'pam_fprintd\.so' "$f"; then
    if grep -q "pam_fprintd\.so.*timeout=5" "$f"; then
      echo "already configured: $f"
    else
      cp -a "$f" "$f.bak.$(date +%s)"
      sed -i '/pam_fprintd\.so/c\'"$line" "$f"
      echo "updated $f (backup: $f.bak.*)"
    fi
  else
    cp -a "$f" "$f.bak.$(date +%s)"
    # Insert after the #%PAM-1.0 header (never line 1), and above the
    # howdy line when present: fingerprint gets its window first, the
    # IR camera only engages after the timeout.
    if grep -q "$howdy_re" "$f"; then
      # Use "|" as the sed address delimiter: the pattern contains "/"
      # (howdy/pam.py), which GNU sed would otherwise treat as the end of
      # the address regex and fail to parse.
      sed -i "\|$howdy_re|i $line" "$f"
    elif head -1 "$f" | grep -q '^#%PAM-1.0'; then
      sed -i "1a $line" "$f"
    else
      sed -i "1i $line" "$f"
    fi
    echo "updated $f (backup: $f.bak.*)"
  fi
done

echo
echo "Test in a new terminal: sudo -k; sudo true"
echo "Order: fingerprint (5 s) -> IR face check (if howdy wired) -> password."
echo "Verify the reader is visible first: fprintd-list \"\$USER\""
