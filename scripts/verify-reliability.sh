#!/usr/bin/env bash
# Measure verify reliability per finger: N claim-verify rounds, one touch
# each. Every round is a fresh claim (the CLI auto-releases on exit), which
# also exercises the claim/release path the lock screen hammers.
#
#   ./scripts/verify-reliability.sh [rounds]   # default 10
#
# Touch the SAME enrolled finger every round (flat, centered, hold ~1 s).
# Prints a per-round log and a summary: X/N matched.
set -u
rounds=${1:-10}
user=${SUDO_USER:-$USER}

matched=0; nomatch=0; errors=0
declare -a log

for i in $(seq 1 "$rounds"); do
  out=$(fprintd-verify "$user" 2>&1)
  res=$(grep -oE 'verify-(match|no-match)' <<< "$out" | head -1)
  err=$(grep -oE 'failed to claim device: .*(AlreadyInUse|No devices)' <<< "$out" | head -1)
  ts=$(date +%H:%M:%S)
  if [[ -n $err ]]; then
    errors=$((errors+1)); log+=("round $i  $ts  CLAIM-FAILED  $err")
  elif [[ $res == verify-match ]]; then
    matched=$((matched+1)); log+=("round $i  $ts  MATCH")
  elif [[ $res == verify-no-match ]]; then
    nomatch=$((nomatch+1)); log+=("round $i  $ts  NO-MATCH")
  else
    errors=$((errors+1)); log+=("round $i  $ts  UNKNOWN  $(tail -1 <<< "$out")")
  fi
  sleep 0.5
done

printf '%s\n' "${log[@]}"
echo
echo "summary: $matched/$rounds matched, $nomatch no-match, $errors errors"
journalctl -u fprintd --no-pager --since "-10 min" 2>/dev/null \
  | grep 'matched finger' | tail -5
