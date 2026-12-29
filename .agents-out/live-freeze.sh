#!/usr/bin/env bash
# Copies what works now into build/live, without sleep, lock and compositor switches
set -e;  cd ~/Projectos/muda; L=${LIVE:-build/live}; mkdir -p $L; rm -f $L/ok
rsync -a --delete --exclude plugin --exclude nix shell/ $L/shell/
rsync -a --delete prototype/profiles/ $L/profiles/
rsync -a --delete build/prefix/lib/qt6/qml/ $L/qml/
rsync -a --delete modules/ $L/modules/; [ ! -e build/plugins/muda-explorer.so ] || cp build/plugins/muda-explorer.so $L/modules/files/ # the look of Explorer, see modules/files/open
mkdir -p $L/tools; cp .agents-out/live-tools/desktop-files tools/mica-bake tools/clipboard-files $L/tools/; cp tools/desktop-files $L/tools/desktop-files.py
python3 - <<'E'
import re
import os
p=os.environ.get('LIVE','build/live')+'/shell/shell.qml'; s=open(p).read()
for d in ("IdleMonitors","GameMode","BlurController","Animations","PowerControl"):
    s,n=re.subn(rf"^    {d} \{{\}}\n","",s,flags=re.M)
s,n=re.subn(r"    Loader \{\n        active: Config\.lock\.enabled.*?\n    \}\n\n","",s,flags=re.S); assert n==2,n
s,n=re.subn(r'active: !profileHost\.activeSlotNames\.includes\("desktop"\)',"active: true",s)
left=[w for w in ("IdleMonitors","GameMode","BlurController","Animations","Lock","PowerControl","PowerManager","modelcheck") if re.search(rf"^\s+(sourceComponent: |component: )?{w}\w* \{{",s,flags=re.M)]; assert not left,left
open(p,'w').write(s)
E
cp .agents-out/live-run.sh $L/run.sh; touch $L/ok
