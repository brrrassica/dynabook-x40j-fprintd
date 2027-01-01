#!/usr/bin/env bash
# Check whether this machine is ready to integrate with vpasskey-btw:
# the fingerprint half (this project) and the vpasskey-btw half.
# Read-only; safe to run as a normal user.
set -uo pipefail

pass=0; fail=0
ok()   { printf '  \033[32mOK\033[0m   %s\n' "$1"; pass=$((pass+1)); }
no()   { printf '  \033[31mMISS\033[0m %s\n' "$1"; fail=$((fail+1)); }
warn() { printf '  \033[33mWARN\033[0m %s\n' "$1"; }

echo "== fingerprint half =="
if command -v fprintd-list >/dev/null; then
  ok "fprintd installed"
  out=$(fprintd-list "${USER:-$(id -un)}" 2>&1)
  count=$(printf '%s\n' "$out" | grep -cE '^[[:space:]]*-[[:space:]]*#[0-9]+' || true)
  if [[ $count -gt 0 ]]; then
    ok "$count finger(s) enrolled"
  else
    no "no enrolled finger (run fprintd-enroll once pairing is approved)"
  fi
else
  no "fprintd not installed"
fi

if grep -q 'pam_fprintd.so' /etc/pam.d/polkit-1 2>/dev/null; then
  # vpasskey-btw requires it in an *auth* line for the polkit prompt path.
  if grep -E '^[^#]*auth' /etc/pam.d/polkit-1 2>/dev/null | grep -q 'pam_fprintd.so'; then
    ok "pam_fprintd in /etc/pam.d/polkit-1 auth stack (polkit prompt path)"
  else
    warn "pam_fprintd present but not in an auth line (polkit prompt path inactive)"
  fi
else
  no "pam_fprintd missing from /etc/pam.d/polkit-1 (run scripts/pam-fingerprint.sh --apply)"
fi

echo
echo "== vpasskey-btw half =="
if [[ -x /usr/lib/passkey-tpm/passkey-tpm-uvd ]]; then
  ok "passkey-tpm service installed"
else
  warn "passkey-tpm not installed yet (run vpasskey-btw ./install.sh after fingerprint works)"
fi

for f in \
  /usr/share/polkit-1/rules.d/50-passkey-tpm-fprintd.rules \
  /usr/share/polkit-1/actions/io.github.dangerousplay.PasskeyTpm1.policy; do
  [[ -e $f ]] && ok "present: $f" || warn "absent:  $f (installed by vpasskey-btw)"
done

if ls /sys/class/tpm/tpm0 2>/dev/null | grep -q .; then
  ok "TPM 2.0 device present"
else
  no "no TPM device in /sys/class/tpm"
fi

vpdir=${VPASSKEY_DIR:-$HOME/projects/vpasskey-btw}
if [[ -x $vpdir/verify.sh ]]; then
  ok "vpasskey-btw checkout found at $vpdir"
  echo "       end-to-end checks live there:"
  echo "         $vpdir/verify.sh --bio      # fingerprint end-to-end"
  echo "         $vpdir/verify.sh --prompt   # prompt backend report"
  echo "         $vpdir/scripts/passkey-doctor.sh"
else
  warn "no vpasskey-btw checkout at $vpdir (set VPASSKEY_DIR to override)"
fi

echo
echo "== verdict =="
# Reflect the verdict in the exit status so callers can gate on it (#24).
if [[ $fail -eq 0 ]]; then
  echo "Ready (or nearly): $pass pass(es), $fail missing."
  exit 0
else
  echo "Not ready yet: $pass pass(es), $fail missing prerequisite(s)."
  echo "See docs/integration-vpasskey.md for the integration plan."
  exit 1
fi
