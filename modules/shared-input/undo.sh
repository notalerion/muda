#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Undo hook for the shared-input module. Stops units and fails if any unit remains active.
set -euo pipefail
here=${BASH_SOURCE[0]%/*}
[[ $here != "${BASH_SOURCE[0]}" ]] || here=.
exec python3 -I "$here/hook.py" undo
