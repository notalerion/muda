// SPDX-License-Identifier: GPL-3.0-or-later
// One pane of a right-click menu, as ContextMenu shows it: button row, rows, line pictures.
// Sizes measured on a real Windows 11 menu (dark, 100 %) and from WinUI's MenuFlyout (MIT).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "signs.js" as Signs

Item {
    id: root

    // Rows: { id, label, icon | image, shortcut, enabled, checked, radio, submenu: [rows] } or { sep: true }
    property var rows: []
    // Buttons above the rows: { id, label, icon, enabled }
    property var buttons: []
    // The old menu behind "Show more options": lower rows, no pictures
    property bool classic: false
    // Opens upwards: grows from its lower edge, with the buttons there
    property bool upwards: false
    // Row that is marked, counted over buttons and rows; -1 none
    property string currentId: ""
    readonly property int current: root.placeOf(root.currentId)
    // Marked with the keyboard: draw the focus frame
    property bool keyboard: false
    // Row whose sub menu is open
    property int opened: -1
    property real reveal: 1
    property int maximumHeight: 4000
    required property DesktopSkin skin

    signal hovered(int index)
    signal clicked(int index)

    readonly property var keyedRows: root.rows.map((r, i) => Object.assign({ key: r.sep ? `line ${root.rows.slice(0, i).filter(o => o.sep).length}` : r.id }, r))
    readonly property bool hasButtons: root.buttons.length > 0 && !root.classic
    readonly property int buttonCount: root.hasButtons ? root.buttons.length : 0
    readonly property int count: root.buttonCount + root.rows.length
    readonly property bool hasMarks: root.rows.some(r => r.checked !== undefined || r.radio !== undefined)
    readonly property bool hasPictures: !root.classic && root.rows.some(r => r.icon || r.image)
    readonly property int rowHeight: root.classic && !root.skin.oneList ? 24 : root.skin.rowHeight
    readonly property int stripHeight: root.hasButtons ? 60 : 0
    readonly property int pictureX: root.hasMarks ? 44 : 15
    readonly property int textX: root.hasPictures ? root.pictureX + 27 : (root.hasMarks || root.classic ? 38 : 15)

    readonly property int contentHeight: root.stripHeight + rowColumn.height + (root.hasButtons ? 0 : 2) + 4

    width: Math.max(root.hasButtons ? root.buttons.length * 65 + 2 : 0, Math.ceil(metrics.widest) + 2, 120)
    height: Math.min(root.contentHeight, root.maximumHeight)

    function enabledAt(index: int): bool {
        const r = root.entryAt(index);
        return Boolean(r) && !r.sep && r.enabled !== false;
    }

    function placeOf(id: string): int {
        if (id === "")
            return -1;
        const button = root.hasButtons ? root.buttons.findIndex(b => b.id === id) : -1;
        const row = root.rows.findIndex(r => r.id === id);
        return button >= 0 || row < 0 ? button : root.buttonCount + row;
    }

    function idAt(index: int): string {
        return index < 0 ? "" : root.entryAt(index)?.id ?? "";
    }

    function mark(index: int): void {
        root.currentId = root.idAt(index);
    }

    function entryAt(index: int): var {
        return index < root.buttonCount ? root.buttons[index] : root.rows[index - root.buttonCount];
    }

    // Top of a row inside this pane
    function rowTop(index: int): real {
        const item = rowRepeater.itemAt(index - root.buttonCount);
        return item ? item.y + rowColumn.y - flick.contentY : 0;
    }

    function showRow(index: int): void {
        const item = index < root.buttonCount ? null : rowRepeater.itemAt(index - root.buttonCount);
        if (item && flick.contentHeight > flick.height)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, item.y - flick.height / 2));
    }

    function picture(name: string): string {
        return String(Signs.picture(name, root.skin.sign, String(root.skin.accent), root.skin.signBack));
    }

    // Widest row: text, shortcut or arrow, and the space around them
    QtObject {
        id: metrics

        // Shortcuts stand in one column, aligned at their left
        readonly property real hints: root.rows.reduce((most, r) => Math.max(most, r.shortcut ? hintFont.advanceWidth(r.shortcut) : 0), 0)
        readonly property real widest: {
            let most = 0;
            for (const r of root.rows) {
                if (r.sep)
                    continue;
                let w = root.textX + labelFont.advanceWidth(r.label ?? "") + 16;
                if (r.shortcut)
                    w += 24 + metrics.hints;
                else if (r.submenu)
                    w += 24 + 12;
                most = Math.max(most, w);
            }
            return Math.min(most, 420);
        }
    }

    FontMetrics {
        id: labelFont

        font.family: root.skin.font
        font.pixelSize: root.classic ? 12 : 14
        font.capitalization: root.skin.capitals ? Font.AllUppercase : Font.MixedCase
    }

    FontMetrics {
        id: hintFont

        font.family: root.skin.font
        font.pixelSize: 12
    }

    Shade {
        skin: root.skin
        target: pane
        // qmllint disable missing-property
        visible: root.visible && root.opacity > 0 && (root.QsWindow.window?.visible ?? true)
        // qmllint enable missing-property
    }

    Rectangle {
        id: pane

        y: root.upwards ? root.height - height : 0
        width: root.width
        height: Math.round(root.height * (0.5 + 0.5 * root.reveal))
        radius: root.skin.radius
        color: root.skin.pane
        border.width: 1
        border.color: root.skin.border

        // Clicks between the rows stay in the menu
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            anchors.fill: parent
            anchors.margins: 1
            clip: true

            Item {
                y: root.upwards ? 0 : parent.height - height
                width: parent.width
                height: root.height - 2

                Row {
                    id: strip

                    visible: root.hasButtons
                    y: root.upwards ? parent.height - root.stripHeight : 0
                    height: root.stripHeight

                    Repeater {
                        model: KeyedRows {
                            objectProp: "id"
                            rows: root.hasButtons ? root.buttons : []
                        }

                        Item {
                            id: button

                            required property var modelData
                            required property int index
                            readonly property bool usable: button.modelData.enabled !== false
                            readonly property bool marked: button.usable && root.current === button.index

                            width: 65
                            height: strip.height

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: root.skin.plateRadius
                                color: !button.marked ? "transparent" : (buttonMouse.pressed ? root.skin.platePressed : root.skin.plate)
                                border.width: button.marked && root.keyboard ? 2 : 0
                                border.color: root.skin.fg
                            }

                            // Thin line between two buttons
                            Rectangle {
                                visible: button.index > 0
                                y: 10
                                width: 1
                                height: parent.height - 20
                                color: root.skin.line
                            }

                            MenuPicture {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 13
                                icon: button.modelData.icon ?? ""
                                opacity: button.usable ? 1 : 0.4
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 34
                                width: Math.min(implicitWidth, parent.width - 6)
                                text: button.modelData.label ?? ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.skin.font
                                font.pixelSize: 12
                                color: button.usable ? root.skin.fg : root.skin.off
                            }

                            MouseArea {
                                id: buttonMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onPositionChanged: root.hovered(button.index)
                                onEntered: root.hovered(button.index)
                                onClicked: if (button.usable) root.clicked(button.index)
                            }
                        }
                    }
                }

                Rectangle {
                    visible: root.hasButtons
                    y: root.upwards ? strip.y - 1 : root.stripHeight - 1
                    width: parent.width
                    height: 1
                    color: root.skin.line
                }

                Flickable {
                    id: flick

                    y: root.upwards ? 0 : root.stripHeight
                    width: parent.width
                    height: parent.height - root.stripHeight
                    contentHeight: rowColumn.height + 4
                    interactive: contentHeight > height + 1
                    boundsBehavior: Flickable.StopAtBounds
                    clip: interactive

                    Column {
                        id: rowColumn

                        y: 2
                        width: parent.width

                        Repeater {
                            id: rowRepeater

                            model: KeyedRows {
                                objectProp: "key"
                                rows: root.keyedRows
                            }

                            Item {
                                id: row

                                required property var modelData
                                required property int index
                                readonly property int place: row.index + root.buttonCount
                                readonly property bool line: Boolean(row.modelData.sep)
                                readonly property bool usable: !row.line && row.modelData.enabled !== false
                                readonly property bool marked: row.usable && (root.current === row.place || root.opened === row.place)
                                readonly property color ink: row.usable ? root.skin.fg : root.skin.off

                                width: rowColumn.width
                                height: row.line ? 9 : root.rowHeight

                                Rectangle {
                                    visible: row.line
                                    y: 4
                                    width: parent.width
                                    height: 1
                                    color: root.skin.line
                                }

                                Rectangle {
                                    visible: row.marked
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 4
                                    anchors.topMargin: root.classic ? 1 : 2
                                    anchors.bottomMargin: root.classic ? 1 : 2
                                    radius: root.skin.plateRadius
                                    color: rowMouse.pressed ? root.skin.platePressed : root.skin.plate
                                    border.width: root.keyboard && root.current === row.place ? 2 : 0
                                    border.color: root.skin.fg
                                }

                                MenuPicture {
                                    visible: Boolean(row.modelData.checked) && !root.skin.oneList
                                    x: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    image: visible ? Signs.picture("checkmark", row.ink) : ""
                                }

                                Rectangle {
                                    visible: Boolean(row.modelData.radio || root.skin.oneList && row.modelData.checked)
                                    x: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.skin.oneList ? 6 : 4
                                    height: width
                                    radius: width / 2
                                    color: root.skin.oneList ? root.skin.accent : row.ink
                                }

                                MenuPicture {
                                    visible: !root.classic
                                    x: root.pictureX
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: row.modelData.icon ?? ""
                                    image: row.modelData.image ?? ""
                                    opacity: row.usable ? 1 : 0.4
                                }

                                Text {
                                    x: root.textX
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - root.textX - (hintText.visible ? metrics.hints + 28 : (arrow.visible ? 40 : 12))
                                    text: row.modelData.label ?? ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font: labelFont.font
                                    color: row.ink
                                }

                                Text {
                                    id: hintText

                                    visible: Boolean(row.modelData.shortcut)
                                    x: parent.width - 14 - metrics.hints
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.modelData.shortcut ?? ""
                                    textFormat: Text.PlainText
                                    font: hintFont.font
                                    color: row.usable ? root.skin.hint : root.skin.off
                                }

                                MenuPicture {
                                    id: arrow

                                    visible: Boolean(row.modelData.submenu)
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12
                                    height: 12
                                    image: visible ? Signs.picture("chevron-right", row.usable ? root.skin.hint : root.skin.off) : ""
                                }

                                MouseArea {
                                    id: rowMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onEntered: root.hovered(row.usable ? row.place : -1)
                                    onPositionChanged: root.hovered(row.usable ? row.place : -1)
                                    onClicked: if (row.usable) root.clicked(row.place)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component MenuPicture: Image {
        property string icon: ""
        property string image: ""

        width: 16
        height: 16
        sourceSize: Qt.size(32, 32)
        source: image !== "" ? image : (icon !== "" ? root.picture(icon) : "")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
