// Adapted from end-4/dots-hyprland (waffle/actionCenter/wifi/WifiControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

ControlPage {
    id: root

    required property bool on
    required property bool canTurn
    property bool turning: false
    required property bool canSearch
    required property var rows
    required property string rowKey
    required property Component row
    required property string emptyText

    signal turned(on: bool)
    signal searchRequested()

    corner: WSwitch {
        Layout.rightMargin: 12
        visible: root.canTurn
        enabled: !root.turning
        checked: root.on
        onToggled: {
            root.turned(checked);
            // It shows what the engine did, not what was asked
            checked = Qt.binding(() => root.on);
        }
    }

    foot: WBorderlessButton {
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
            rightMargin: 12
        }
        enabled: root.canSearch
        onClicked: root.searchRequested()

        contentItem: FluentIcon {
            icon: "arrow-counterclockwise"
        }
    }

    StyledListView {
        id: list

        property Item openRow: null

        function closeOthers(row: Item): void {
            if (openRow && openRow !== row)
                openRow.expanded = false;
            openRow = row;
        }

        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        spacing: 4
        delegate: root.row
        model: KeyedRows {
            rows: root.rows
            objectProp: root.rowKey
        }

        WText {
            visible: list.count === 0
            anchors.centerIn: parent
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Looks.colors.subfg
            text: root.emptyText
        }
    }
}
