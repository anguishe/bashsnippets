#!/bin/bash
# Explained line-by-line: https://bashsnippets.xyz/snippets/sudo-rs-unknown-setting-authenticate
# Script: find-authenticate-defaults.sh
# Purpose: Find sudoers "Defaults !authenticate" lines that sudo-rs rejects, before they lock you out
# Usage: sudo ./find-authenticate-defaults.sh   (on a broken 26.04 box: sudo.ws ./find-authenticate-defaults.sh)
# Tested: Ubuntu 26.04.1 LTS (sudo-rs 0.2.13), Ubuntu 24.04 LTS
set -euo pipefail

# ── CONFIGURATION ──────────────────────────────────────────────
SUDOERS_FILES=(/etc/sudoers /etc/sudoers.d/*)   # same files sudo reads via @includedir
RS_VISUDO="/usr/lib/cargo/bin/visudo"           # sudo-rs's own checker, present on 26.04

# ── CONSTANTS ──────────────────────────────────────────────────
CHECK="✓"
CROSS="✗"

if [[ $EUID -ne 0 ]]; then
  echo "$CROSS run as root: /etc/sudoers.d is readable by root only" >&2
  exit 1
fi

found=0

# 1. Plain grep works before the upgrade, when sudo-rs is not installed yet.
#    Matches Defaults, Defaults:user, Defaults@host, Defaults>runas and Defaults!cmd forms.
while IFS= read -r hit; do
  found=1
  file="${hit%%:*}"; rest="${hit#*:}"; line="${rest%%:*}"; text="${rest#*:}"
  echo "$CROSS $file:$line: $text"
  if [[ "$text" =~ ^[[:space:]]*Defaults:([^[:space:]]+) ]]; then
    who="${BASH_REMATCH[1]}"
    echo "    replace with NOPASSWD: on ${who}'s rules, e.g. ${who} ALL=(ALL:ALL) NOPASSWD: ALL"
  else
    echo "    replace with NOPASSWD: on the rules it covered, e.g. %sudo ALL=(ALL:ALL) NOPASSWD: ALL"
  fi
done < <(grep -HnE '^[[:space:]]*Defaults([:@>!][^[:space:]]+)?[[:space:]].*\bauthenticate\b' \
           "${SUDOERS_FILES[@]}" 2>/dev/null || true)

# 2. On 26.04, ask sudo-rs itself: it also reports any other setting it does not know.
if [[ -x "$RS_VISUDO" ]]; then
  if rs_out=$("$RS_VISUDO" -c 2>&1); then
    echo "$CHECK sudo-rs visudo -c: no errors"
  else
    found=1
    echo "$CROSS sudo-rs visudo -c reports:"
    printf '%s\n' "$rs_out" | sed 's/^/    /'
  fi
fi

if [[ $found -eq 0 ]]; then
  echo "$CHECK no authenticate Defaults found"
  exit 0
fi
exit 1
