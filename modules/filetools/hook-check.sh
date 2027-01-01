#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# What is missing for some of the tools; none of it stops the rest
say=''
need() { command -v "$1" >/dev/null || say+="$2 needs $3. "; }
need vips "Changing pictures" libvips; need qpdf "PDF" qpdf; need ffmpeg "Films and sound" ffmpeg; need 7z "Archives" 7zip; need pdftotext "Searching in PDF" poppler; need bwrap "Searching in PDF" bubblewrap
[[ -x $(dirname "$(readlink -f "$0")")/../../build/plugins/muda-find ]] || say+="File search in Start was not built (package rust). "
[[ ! $say ]] || echo "$say"
