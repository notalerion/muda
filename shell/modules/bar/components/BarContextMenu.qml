// SPDX-License-Identifier: GPL-3.0-or-later
// Right click on the bar: the same entries as the other styles, in the simple menu of the nothing style
// with our colours and letters.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus

QtObject {
    id: root

    required property Item bar
    required property string screenName

    readonly property string dir: Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles")
    property var menu: null
    property var entries: null

    readonly property QtObject pal: QtObject {
        readonly property color s1: Colours.palette.surfaceContainer
        readonly property color s3: Colours.palette.surfaceContainerHighest
        readonly property color fg: Colours.palette.onSurface
        readonly property color accent: Colours.palette.primary
        readonly property font letters: root.bar.Tokens.font.body.small
    }

    function open(part: string, y: real): void {
        if (!SettingsKit.services)
            return;
        if (!root.menu) {
            const made = Qt.createComponent(`file://${root.dir}/styles/nothing/GlyphMenu.qml`);
            root.menu = made.createObject(root.bar, { pal: root.pal, side: "left" });
            // A library of functions can only be imported by its place
            root.entries = Qt.createQmlObject(`import QtQml; import "file://${root.dir}/slots/bar/menu.js" as Menu; QtObject { function items(p, s, n, a) { return Menu.items(p, s, n, a); } }`, root.bar);
            if (!root.menu) {
                console.warn(`Bar menu: ${made.errorString()}`);
                return;
            }
        }
        root.menu.open(root.bar, root.bar.width + 6, y, root.entries.items(part, SettingsKit.services, root.screenName, null));
    }
}
