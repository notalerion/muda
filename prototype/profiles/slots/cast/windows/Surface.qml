// SPDX-License-Identifier: GPL-3.0-or-later
// Win + K: the televisions that can show this screen
// From: slots/project/windows/Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var cast: root.services.cast

    slot: "cast"
    side: "right"

    function openSettings(): void {
        root.dismiss();
        root.services.session.openSettings("display");
    }

    card: WScreensCard {
        title: root.tr("Cast")
        onSettingsAsked: root.openSettings()
        Component.onCompleted: root.cast.hold(true)
        Component.onDestruction: root.cast?.hold(false)
        Keys.onPressed: event => event.accepted = root.cast.pressed(event)

        WIndeterminateProgressBar {
            Layout.fillWidth: true
            visible: root.cast.busy
        }

        WText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 4
            visible: text !== ""
            wrapMode: Text.Wrap
            text: root.cast.sentence
            color: Looks.colors.subfg
        }

        ListView {
            id: list

            Layout.fillWidth: true
            implicitHeight: Math.min(contentHeight, 320)
            visible: count > 0
            clip: true
            spacing: 4
            model: root.cast.choices
            currentIndex: root.cast.current

            delegate: WChoiceButton {
                id: choice

                required property var modelData
                required property int index

                width: list.width
                implicitHeight: Looks.text(48)
                focusPolicy: Qt.NoFocus
                checked: root.cast.current === choice.index
                text: choice.modelData.name
                icon.name: "desktop"
                onClicked: root.cast.start(choice.modelData.id)
            }
        }

        WBorderedButton {
            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: 32
            visible: root.cast.action !== ""
            focusPolicy: Qt.NoFocus
            text: root.cast.action
            horizontalAlignment: Text.AlignHCenter
            onClicked: root.cast.press()
        }
    }
}
