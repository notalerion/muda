#!/bin/sh
# A group of its own for the user's program: it lives on when the shell ends, and is not counted as its memory
if systemctl --user show -P Version >/dev/null 2>&1; then
    exec systemd-run --user --scope --quiet --collect --slice=app.slice -- "$@"
fi
exec "$@"
