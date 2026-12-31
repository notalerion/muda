// SPDX-License-Identifier: GPL-3.0-or-later
// The rows of a taskbar menu, sizes of Windows 11: row 32, line 9, text 14.
// Items: { text, action, iconName | iconSource, enabled, checked, children, handle }, { type: "separator" },
// { type: "header", text }. `more`: rows that a right click on this one opens beside it.
// Or a menu a program sends (handle), such as that of a tray icon.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

ColumnLayout {
    id: root

    property var model: []
    property var handle: null
    property bool active: true
    property int minimumWidth: 168
    property var current: null
    property var asked: null // the row whose `more` is open

    onCurrentChanged: root.asked = null

    function named(list: var): var {
        const seen = {};
        return list.map(i => {
            const name = `${i.type ?? ""} ${i.text ?? ""}`;
            seen[name] = (seen[name] ?? 0) + 1;
            return Object.assign({ key: `${name} ${seen[name]}` }, i);
        });
    }

    readonly property var items: !root.active ? [] : root.handle ? [...(opener.children?.values ?? [])].map(e => ({
                key: e,
                type: e.isSeparator ? "separator" : "",
                text: String(e.text ?? ""),
                iconSource: String(e.icon ?? ""),
                enabled: e.enabled,
                checked: e.buttonType !== QsMenuButtonType.None && e.checkState !== Qt.Unchecked,
                checkable: e.buttonType !== QsMenuButtonType.None,
                handle: e.hasChildren ? e : null,
                action: () => e.triggered()
            })) : root.named(root.model ?? [])
    readonly property bool hasIcons: root.items.some(i => i.iconName || i.iconSource || i.checkable)

    signal done()

    function pick(key: var): void {
        const item = root.items.find(i => i.key === key);
        if (!item || item.type || item.enabled === false)
            return;
        if (item.handle || item.children) {
            root.current = key;
            return;
        }
        root.done();
        item.action?.();
    }

    function step(by: int): void {
        for (let n = 0, i = root.items.findIndex(e => e.key === root.current); n < root.items.length; n++) {
            i = (i + by + root.items.length) % root.items.length;
            if (!root.items[i].type && root.items[i].enabled !== false) {
                root.current = root.items[i].key;
                return;
            }
        }
    }

    spacing: 0
    focus: true
    Keys.onUpPressed: root.step(-1)
    Keys.onDownPressed: root.step(1)
    Keys.onReturnPressed: root.pick(root.current)
    Keys.onEnterPressed: root.pick(root.current)
    Keys.onSpacePressed: root.pick(root.current)

    QsMenuOpener {
        id: opener

        menu: root.handle
    }

    Repeater {
        model: KeyedRows {
            objectProp: "key"
            rows: root.items
        }

        Item {
            id: row

            required property var modelData
            required property int index
            readonly property bool plain: !row.modelData.type
            readonly property bool on: row.modelData.enabled !== false
            readonly property bool marked: root.current === row.modelData.key
            readonly property var sub: row.modelData.handle ?? row.modelData.children ?? (root.asked === row.modelData.key ? row.modelData.more ?? null : null)
            readonly property color ink: row.on ? Looks.colors.fg : (Looks.dark ? "#5DFFFFFF" : "#5C000000")

            Layout.fillWidth: true
            Layout.topMargin: row.index === 0 ? 2 : 0
            Layout.bottomMargin: row.index === root.items.length - 1 ? 2 : 0
            implicitHeight: row.modelData.type === "separator" ? 5 : 32
            implicitWidth: row.modelData.type === "separator" ? 0 : Math.min(360, Math.max(root.minimumWidth, label.x + label.implicitWidth + (row.sub ? 40 : 16)))

            Rectangle {
                visible: row.modelData.type === "separator"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Looks.dark ? "#15FFFFFF" : "#0F000000"
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                visible: row.plain && row.on && (row.marked || area.containsMouse)
                radius: Looks.radius.medium
                color: area.pressed ? (Looks.dark ? "#0AFFFFFF" : "#06000000") : (Looks.dark ? "#0FFFFFFF" : "#09000000")
            }

            Item {
                x: 15
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                visible: row.plain
                opacity: row.on ? 1 : 0.4

                FluentIcon {
                    anchors.fill: parent
                    visible: row.modelData.checked === true || Boolean(row.modelData.iconName)
                    implicitSize: 16
                    genuine: true
                    icon: row.modelData.checked === true ? "checkmark" : (row.modelData.iconName ?? "")
                }

                Image {
                    anchors.fill: parent
                    visible: row.modelData.checked !== true
                    source: row.modelData.iconSource ?? ""
                    sourceSize: Qt.size(32, 32)
                    cache: false
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    fillMode: Image.PreserveAspectFit
                    mipmap: true
                }
            }

            WText {
                id: label

                visible: row.modelData.type !== "separator"
                x: row.modelData.type === "header" || !root.hasIcons ? 15 : 42
                width: row.width - x - (row.sub ? 40 : 12)
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.text ?? ""
                elide: Text.ElideRight
                font.pixelSize: row.modelData.type === "header" ? Looks.font.pixelSize.normal : Looks.font.pixelSize.large
                font.weight: row.modelData.type === "header" ? Looks.font.weight.strong : Looks.font.weight.regular
                color: row.ink
            }

            FluentIcon {
                visible: Boolean(row.sub)
                anchors.verticalCenter: parent.verticalCenter
                x: row.width - 26
                implicitSize: 12
                genuine: true
                icon: "chevron-right"
                color: Looks.colors.subfg
            }

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                enabled: row.plain
                onEntered: root.current = row.on ? row.modelData.key : null
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: event => {
                    if (event.button === Qt.RightButton && row.modelData.more)
                        root.asked = row.modelData.key;
                    else
                        root.pick(row.modelData.key);
                }
            }

            // By address, because a menu inside a menu would load itself
            Loader {
                id: subLoader

                active: row.marked && Boolean(row.sub)
                source: active ? Qt.resolvedUrl("SubMenu.qml") : ""
                onLoaded: {
                    // qmllint disable missing-property
                    subLoader.item.anchorItem = row;
                    subLoader.item.handle = row.modelData.handle ?? null;
                    subLoader.item.model = row.modelData.children ?? row.modelData.more ?? [];
                    // qmllint enable missing-property
                }
            }

            Connections {
                target: subLoader.item
                ignoreUnknownSignals: true

                function onDone(): void {
                    root.done();
                }
            }
        }
    }
}
