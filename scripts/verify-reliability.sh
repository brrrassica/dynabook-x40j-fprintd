#!/usr/bin/env bash
# Measure verify reliability per finger: N claim-verify rounds, one touch
# each. Every round is a fresh claim (the CLI auto-releases on exit), which
# also exercises the claim/release path the lock screen hammers.
#
#   ./scripts/verify-reliability.sh [rounds]   # default 10
#
# Feedback is live: "finger detected" appears as soon as the sensor sees a
# touch (from the fprintd journal), and the match/no-match verdict prints
# the moment each round ends — no waiting for the whole run to finish.
#
# Touch the SAME enrolled finger every round (flat, centered, hold ~1 s).
# Ends with a summary: X/N matched.
set -u
rounds=${1:-10}
user=${SUDO_USER:-${USER:-$(id -un)}}
tmp=$(mktemp)
pid=
# Interrupting the poll loop is the normal way to abort while waiting for a
# touch; without this the background fprintd-verify survives and keeps the
# sensor claimed, so later rounds fail with AlreadyInUse (#23).
cleanup() { [[ -n $pid ]] && kill "$pid" 2>/dev/null; rm -f "$tmp"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

say() { printf '%s\n' "$*"; }

matched=0; nomatch=0; errors=0
t0=$(date +%s)

for i in $(seq 1 "$rounds"); do
  ts=$(date +%H:%M:%S)
  start_ms=$(date +%s%3N)
  cursor=$(journalctl -u fprintd -n 0 --show-cursor --no-pager 2>/dev/null | sed -n 's/.*-- cursor: //p')

  say "round $i/$rounds  $ts  touch the sensor..."
  fprintd-verify "$user" >"$tmp" 2>&1 &
  pid=$!

  # Live touch feedback while the scan window is open.
  touch_seen=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$touch_seen" = 0 ] && [ -n "$cursor" ]; then
      ev=$(journalctl -u fprintd --no-pager --after-cursor "$cursor" 2>/dev/null | grep -m1 'Finger present 1')
      if [ -n "$ev" ]; then
        touch_seen=1
        say "          $(awk '{print $3}' <<<"$ev")  finger detected, evaluating..."
      fi
    fi
    sleep 0.3
  done
  wait "$pid"
  pid=   # reaped: cleanup must not signal a stale PID on a later exit (#23)

  dur=$(( ($(date +%s%3N) - start_ms + 500) / 1000 ))
  res=$(grep -oE 'verify-(match|no-match)' "$tmp" | head -1)
  err=$(grep -oE 'transfer timed out|Operation was cancelled|AlreadyInUse|failed to claim device[^$]*' "$tmp" | head -1)

  if [[ -n $err ]]; then
    errors=$((errors+1))
    say "          result: ERROR after ${dur}s  ($err)"
  elif [[ $res == verify-match ]]; then
    matched=$((matched+1))
    say "          result: MATCH  (${dur}s)"
  elif [[ $res == verify-no-match ]]; then
    nomatch=$((nomatch+1))
    say "          result: NO-MATCH after ${dur}s  (sensor saw the finger and rejected it)"
  else
    errors=$((errors+1))
    say "          result: UNKNOWN after ${dur}s  ($(tail -1 "$tmp"))"
  fi
  sleep 0.5
done

elapsed=$(( $(date +%s) - t0 ))
say
say "summary: $matched/$rounds matched, $nomatch no-match, $errors errors  (${elapsed}s total)"
journalctl -u fprintd --no-pager --since "-$((elapsed + 60))s" 2>/dev/null \
  | grep 'matched finger' | tail -5

# Reflect the verdict in the exit status so callers can gate on it (#29):
# a fully failed run previously fell off the end of `tail` and exited 0.
if (( errors > 0 || matched < rounds )); then
  exit 1
fi
