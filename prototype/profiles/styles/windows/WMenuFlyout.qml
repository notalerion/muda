// SPDX-License-Identifier: GPL-3.0-or-later
// One pane of a right-click menu, as WContextMenu shows it: button row, rows, line pictures.
// Sizes measured on a real Windows 11 menu (dark, 100 %) and from WinUI's MenuFlyout (MIT).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "icons/menu-icons.js" as MenuIcons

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
    property int current: -1
    // Marked with the keyboard: draw the focus frame
    property bool keyboard: false
    // Row whose sub menu is open
    property int opened: -1
    property real reveal: 1
    property int maximumHeight: 4000
    // Other styles: { pane, border, fg, hint, line, plate, accent, radius, plateRadius, rowHeight, font, capitals }
    property var skin: null

    signal hovered(int index)
    signal clicked(int index)

    readonly property bool hasButtons: root.buttons.length > 0 && !root.classic
    readonly property int buttonCount: root.hasButtons ? root.buttons.length : 0
    readonly property int count: root.buttonCount + root.rows.length
    readonly property bool hasMarks: root.rows.some(r => r.checked !== undefined || r.radio !== undefined)
    readonly property bool hasPictures: !root.classic && root.rows.some(r => r.icon || r.image)
    readonly property int rowHeight: root.skin ? root.skin.rowHeight : root.classic ? 24 : 32
    readonly property int stripHeight: root.hasButtons ? 60 : 0
    readonly property int pictureX: root.hasMarks ? 44 : 15
    readonly property int textX: root.hasPictures ? root.pictureX + 27 : (root.hasMarks || root.classic ? 38 : 15)

    readonly property color fg: root.skin ? root.skin.fg : Looks.dark ? "#FFFFFF" : "#E4000000"
    readonly property color hint: root.skin ? root.skin.hint : Looks.dark ? "#C5FFFFFF" : "#9E000000"
    readonly property color disabledFg: root.skin ? ColorUtils.applyAlpha(root.skin.fg, 0.36) : Looks.dark ? "#5DFFFFFF" : "#5C000000"
    readonly property color line: root.skin ? root.skin.line : Looks.dark ? "#15FFFFFF" : "#0F000000"
    readonly property color plateHover: root.skin ? root.skin.plate : Looks.dark ? "#0FFFFFFF" : "#09000000"
    readonly property color platePressed: root.skin ? root.skin.plate : Looks.dark ? "#0AFFFFFF" : "#06000000"

    readonly property int contentHeight: root.stripHeight + rowColumn.height + (root.hasButtons ? 0 : 2) + 4

    width: Math.max(root.hasButtons ? root.buttons.length * 65 + 2 : 0, Math.ceil(metrics.widest) + 2, 120)
    height: Math.min(root.contentHeight, root.maximumHeight)

    function enabledAt(index: int): bool {
        const r = root.entryAt(index);
        return Boolean(r) && !r.sep && r.enabled !== false;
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
        return String(MenuIcons.picture(name, Looks.dark ? "#F0F0F0" : "#303030", String(Looks.colors.accent), Looks.dark ? "#000000" : "#FFFFFF"));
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

        font.family: root.skin?.font ?? Looks.font.family.ui
        font.pixelSize: root.classic ? 12 : 14
        font.capitalization: root.skin?.capitals ? Font.AllUppercase : Font.MixedCase
    }

    FontMetrics {
        id: hintFont

        font.family: root.skin?.font ?? Looks.font.family.ui
        font.pixelSize: 12
    }

    WRectangularShadow {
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
        radius: root.skin?.radius ?? Looks.radius.large
        color: root.skin ? root.skin.pane : ColorUtils.applyAlpha(Looks.tinted(Looks.dark ? "#2C2C2C" : "#F9F9F9"), !Looks.effectiveTransparency ? 1 : (Looks.dark ? 0.82 : 0.80))
        border.width: 1
        border.color: root.skin ? root.skin.border : Looks.dark ? "#59000000" : "#24000000"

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
                        model: root.hasButtons ? root.buttons : []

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
                                radius: Looks.radius.medium
                                color: !button.marked ? "transparent" : (buttonMouse.pressed ? root.platePressed : root.plateHover)
                                border.width: button.marked && root.keyboard ? 2 : 0
                                border.color: root.fg
                            }

                            // Thin line between two buttons
                            Rectangle {
                                visible: button.index > 0
                                y: 10
                                width: 1
                                height: parent.height - 20
                                color: root.line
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
                                font.family: Looks.font.family.ui
                                font.pixelSize: 12
                                color: button.usable ? root.fg : root.disabledFg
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
                    color: root.line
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

                            model: root.rows

                            Item {
                                id: row

                                required property var modelData
                                required property int index
                                readonly property int place: row.index + root.buttonCount
                                readonly property bool line: Boolean(row.modelData.sep)
                                readonly property bool usable: !row.line && row.modelData.enabled !== false
                                readonly property bool marked: row.usable && (root.current === row.place || root.opened === row.place)
                                readonly property color ink: row.usable ? root.fg : root.disabledFg

                                width: rowColumn.width
                                height: row.line ? 9 : root.rowHeight

                                Rectangle {
                                    visible: row.line
                                    y: 4
                                    width: parent.width
                                    height: 1
                                    color: root.line
                                }

                                Rectangle {
                                    visible: row.marked
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 4
                                    anchors.topMargin: root.classic ? 1 : 2
                                    anchors.bottomMargin: root.classic ? 1 : 2
                                    radius: root.skin?.plateRadius ?? Looks.radius.medium
                                    color: rowMouse.pressed ? root.platePressed : root.plateHover
                                    border.width: root.keyboard && root.current === row.place ? 2 : 0
                                    border.color: root.fg
                                }

                                FluentIcon {
                                    visible: Boolean(row.modelData.checked) && !root.skin
                                    x: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "checkmark"
                                    implicitSize: 14
                                    color: row.ink
                                }

                                Rectangle {
                                    visible: Boolean(row.modelData.radio || root.skin && row.modelData.checked)
                                    x: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.skin ? 6 : 4
                                    height: width
                                    radius: width / 2
                                    color: root.skin ? root.skin.accent : row.ink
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
                                    color: row.usable ? root.hint : root.disabledFg
                                }

                                FluentIcon {
                                    id: arrow

                                    visible: Boolean(row.modelData.submenu)
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "chevron-right"
                                    implicitSize: 12
                                    color: row.usable ? root.hint : root.disabledFg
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
