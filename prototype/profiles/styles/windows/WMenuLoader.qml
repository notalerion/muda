// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at WMenu and slots/lock/windows/Flyout.qml; this one is WMenu filled from rows
pragma ComponentBehavior: Bound

import QtQuick
import QtQml

Loader {
    id: root

    property var rows: () => []
    property bool up: false
    property bool fromRight: false
    readonly property bool shown: Boolean((root.item as WMenu)?.visible)

    signal leave

    function open(): void {
        root.active = true;
        const menu = root.item as WMenu;
        menu.x = Qt.binding(() => root.fromRight ? root.parent.width - menu.implicitWidth : 0);
        menu.y = Qt.binding(() => root.up ? -menu.implicitHeight - 4 : root.parent.height);
        menu.open();
    }

    function popup(): void {
        root.active = true;
        (root.item as WMenu).popup();
    }

    function close(): void {
        (root.item as WMenu)?.close();
    }

    active: false
    sourceComponent: WMenu {
        id: menu

        readonly property var entries: root.rows()

        downDirection: !root.up
        hasIcons: menu.entries.some(e => e.sign)
        onClosed: Qt.callLater(() => root.active = false)

        Instantiator {
            model: menu.entries
            onObjectAdded: (index, item) => menu.insertItem(index, item)
            onObjectRemoved: (index, item) => menu.removeItem(item)

            delegate: WMenuItem {
                required property var modelData

                icon.name: modelData.sign ?? ""
                text: modelData.text
                checked: Boolean(modelData.checked)
                onTriggered: {
                    const entry = modelData;
                    if (entry.leaves)
                        root.leave();
                    entry.run();
                }
            }
        }
    }
}
