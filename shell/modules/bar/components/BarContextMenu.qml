// SPDX-License-Identifier: GPL-3.0-or-later
// Right click on the bar: the same entries as the other styles, in our colours and letters
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus
import qs.pieces

QtObject {
    id: root

    required property Item bar
    required property string screenName

    readonly property string dir: Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles")
    property var entries: null

    readonly property BarMenu menu: BarMenu {
        side: "left"
        letters: root.bar.Tokens.font.body.small
        pal: ({
                s1: Colours.palette.surfaceContainer,
                s3: Colours.palette.surfaceContainerHighest,
                fg: Colours.palette.onSurface,
                accent: Colours.palette.primary
            })
    }

    function open(part: string, y: real): void {
        if (!SettingsKit.services)
            return;
        if (!root.entries)
            root.entries = Qt.createQmlObject(`import QtQml; import "file://${root.dir}/slots/bar/menu.js" as Menu; QtObject { function items(p, s, n, a) { return Menu.items(p, s, n, a); } }`, root.bar);
        root.menu.open(root.bar, root.bar.width + 6, y, root.entries.items(part, SettingsKit.services, root.screenName, null));
    }
}
