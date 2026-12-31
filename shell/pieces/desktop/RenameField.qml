// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of DesktopIcons.qml
import QtQuick

OverDesktop {
    id: root

    required property DesktopSkin skin
    required property var item
    required property var metrics

    signal done(name: string)
    signal dismissed

    besideBars: true

    FocusScope {
        anchors.fill: parent
        focus: true

        MouseArea {
            anchors.fill: parent
            onClicked: root.done(field.text)
        }

        Rectangle {
            x: Math.max(4, Math.min(Math.round((root.item?.x ?? 4) + (root.metrics.cellW - width) / 2), root.width - width - 4))
            y: Math.max(4, Math.round((root.item?.y ?? 4) + root.metrics.top + root.metrics.iconPx + 2))
            width: Math.max(root.metrics.cellW + 24, 108)
            height: 26
            radius: 4
            color: root.skin.sheet
            border {
                width: 1
                color: root.skin.fieldBorder
            }

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 2
                radius: 1
                color: root.skin.accent
            }

            TextInput {
                id: field

                anchors {
                    fill: parent
                    leftMargin: 6
                    rightMargin: 6
                    bottomMargin: 2
                }
                focus: true
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                clip: true
                color: root.skin.fg
                selectionColor: Qt.alpha(root.skin.accent, 0.35)
                selectedTextColor: root.skin.fg
                font {
                    family: root.skin.font
                    pixelSize: 12
                }

                Component.onCompleted: {
                    const name = String(root.item.entry.name ?? "");
                    const dot = root.item.entry.isDir ? -1 : name.lastIndexOf(".");
                    field.text = name;
                    field.forceActiveFocus();
                    field.select(0, dot > 0 ? dot : name.length);
                }
                onAccepted: root.done(field.text)
                Keys.onEscapePressed: root.dismissed()

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }
    }
}
