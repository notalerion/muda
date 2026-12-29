#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
exec python3 -B "$(dirname "$(readlink -f "$0")")/care.py" apply </dev/null
