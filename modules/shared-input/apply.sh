#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Apply hook for the shared-input module. Idempotent; preserves configured peers.
set -euo pipefail
here=${BASH_SOURCE[0]%/*}
[[ $here != "${BASH_SOURCE[0]}" ]] || here=.
exec python3 -I "$here/hook.py" apply
