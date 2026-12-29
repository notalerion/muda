// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls

// A question in the middle of the window, the rest is dimmed: title, content, two buttons
Controls.Popup {
    id: root

    property var page: null
    property string title: ""
    property string accept: ""
    property string refuse: root.page?.tr("Cancel") ?? ""
    property bool ready: true
    // The first button does not close it: whoever uses it does, when the answer is good
    property bool stays: false
    default property alias content: body.data
    property bool agreed: false

    onOpened: root.agreed = false
    onClosed: {
        if (!root.agreed)
            root.refused();
    }

    signal accepted
    // Closed in any other way than with the first button
    signal refused

    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(448, (parent?.width ?? 448) - 32)
    padding: 1
    modal: true
    // Escape reaches it only with the focus
    focus: true
    closePolicy: Controls.Popup.CloseOnEscape

    Controls.Overlay.modal: Rectangle {
        color: "#4d000000"
    }

    background: Rectangle {
        radius: 8
        color: root.page?.kit?.flyoutBg ?? "#2c2c2c"
        border.width: 1
        border.color: root.page?.kit?.windowBorder ?? "#3d3d3d"
    }

    contentItem: Column {
        Column {
            x: 24
            width: parent.width - 48
            topPadding: 24
            bottomPadding: 24
            spacing: 12

            Label {
                width: parent.width
                page: root.page
                text: root.title
                textFormat: Text.PlainText
                font.pixelSize: 20
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Column {
                id: body

                width: parent.width
                spacing: 4
            }
        }
        Rectangle {
            width: parent.width
            height: 80
            bottomLeftRadius: 7
            bottomRightRadius: 7
            color: root.page?.kit?.bg ?? "#202020"

            Row {
                x: 24
                y: 24
                spacing: 8

                PushButton {
                    page: root.page
                    primary: true
                    enabled: root.ready
                    width: (root.width - 58) / 2
                    text: root.accept
                    onClicked: {
                        if (!enabled)
                            return;
                        root.agreed = true;
                        if (!root.stays)
                            root.close();
                        root.accepted();
                    }
                }
                PushButton {
                    page: root.page
                    width: (root.width - 58) / 2
                    text: root.refuse
                    onClicked: root.close()
                }
            }
        }
    }
}
