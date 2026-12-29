#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Check hook for the shared-input module. Compares real systemd unit state with module switch.
set -euo pipefail
here=${BASH_SOURCE[0]%/*}
[[ $here != "${BASH_SOURCE[0]}" ]] || here=.
exec python3 -I "$here/hook.py" check
