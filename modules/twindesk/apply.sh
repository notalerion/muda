#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
exec python3 -I "$(dirname "$(realpath "$0")")/twindesk.py" apply
