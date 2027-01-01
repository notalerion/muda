// SPDX-License-Identifier: GPL-3.0-or-later
// From: default/AppPage.qml and nothing/AppPage.qml: the pictures of a program in a row, each opens large. A style draws one
import QtQuick
import "kit" as Kit

ListView {
    id: root

    required property ProgramPage page
    required property Component picture     // its parent has shotIndex and activeFocus
    property int cursorShape: Qt.ArrowCursor
    readonly property string shownOf: page.ident

    onShownOfChanged: root.positionViewAtBeginning()
    visible: page.shots.length > 0
    orientation: ListView.Horizontal
    spacing: 12
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: Kit.KeyedRows {
        objectProp: "key"
        rows: root.page.shots
    }

    delegate: Loader {
        id: shot

        required property var modelData
        required property int index
        readonly property int shotIndex: modelData.index

        function use(): void {
            root.page.large = index;
        }

        height: root.height
        width: Math.min(root.width, Math.round(height * (modelData.width / modelData.height || 16 / 9)))
        sourceComponent: root.picture
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: modelData.caption || root.page.model.tr("Picture %1 of %2").arg(index + 1).arg(root.page.shots.length)
        Accessible.onPressAction: use()
        Keys.onReturnPressed: use()
        Keys.onSpacePressed: use()
        onActiveFocusChanged: if (activeFocus) root.positionViewAtIndex(index, ListView.Contain)

        MouseArea {
            z: 1
            anchors.fill: parent
            cursorShape: root.cursorShape
            onClicked: shot.use()
        }
    }
}
