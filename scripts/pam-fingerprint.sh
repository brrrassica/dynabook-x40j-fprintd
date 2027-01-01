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
# Canonical-entry predicate. The value boundaries ([[:space:]]/$) after
# "timeout=5" keep timeout=50/500 from matching, and the leading [^#]
# ignores commented-out lines.
canon_re='^[^#]*pam_fprintd\.so[[:space:]]+max-tries=1[[:space:]]+timeout=5([[:space:]]|$)'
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

  # Count pam_fprintd entries once: the dry-run preview and the apply
  # branch must agree on what counts as configured (#14), and the
  # anchored canonical check keeps timeout=50/500 from matching
  # timeout=5 (#13).
  n_pam=$(grep -c 'pam_fprintd\.so' "$preview" || true)
  n_canon=$(grep -Ec "$canon_re" "$preview" || true)

  if [[ $mode == dry-run ]]; then
    echo "== $f (dry run) =="
    if [[ $n_pam -eq 0 ]]; then
      echo "  would insert above the howdy line (or after the header): $line"
    elif [[ $n_pam -eq 1 && $n_canon -eq 1 ]]; then
      grep 'pam_fprintd\.so' "$preview" | sed 's/^/  current: /'
    else
      grep 'pam_fprintd\.so' "$preview" | sed 's/^/  current: /'
      # Mirror the apply branch: an entry exists but is not canonical
      # (different options or duplicated), so --apply will rewrite it.
      echo "  would update to: $line"
    fi
    continue
  fi

  if [[ $n_pam -eq 1 && $n_canon -eq 1 ]]; then
    echo "already configured: $f"
  else
    cp -a "$f" "$f.bak.$(date +%s)"
    # Normalize to exactly one entry: drop every pam_fprintd line
    # (duplicates or stale options) so PAM never stacks two
    # pam_fprintd invocations, then insert a single canonical line.
    sed -i '/pam_fprintd\.so/d' "$f"
    # Insert after the #%PAM-1.0 header (never line 1), and above the
    # howdy line when present: fingerprint gets its window first, the
    # IR camera only engages after the timeout.
    if first_howdy=$(grep -m1 -n "$howdy_re" "$f"); then
      # Insert above the *first* howdy line only: sed's "i" fires at every
      # regex-address match, so a second (stale or duplicate) howdy entry
      # would stack a second pam_fprintd line (#22). Address the first
      # match by line number instead of by regex.
      n_howdy=${first_howdy%%:*}
      sed -i "${n_howdy}i $line" "$f"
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
