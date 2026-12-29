#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
exec python3 -B "$(dirname "$(readlink -f "$0")")/hook.py" undo
