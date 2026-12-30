#!/usr/bin/env bash
# run-role.sh CHOICE... -- OTHER... -- ARG...   the chosen program, else the first other one installed
choice=() others=()
while (($#)) && [[ $1 != -- ]]; do choice+=("$1"); shift; done; shift
while (($#)) && [[ $1 != -- ]]; do others+=("$1"); shift; done; shift
((${#choice[@]})) && command -v -- "${choice[0]}" >/dev/null && exec "${choice[@]}" "$@"
for p in "${others[@]}"; do command -v -- "$p" >/dev/null && exec "$p" "$@"; done
exec notify-send -a Muda -i dialog-warning "No program found" "Choose one in Settings, Default apps"
