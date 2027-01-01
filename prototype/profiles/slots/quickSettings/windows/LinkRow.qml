// Adapted from end-4/dots-hyprland (waffle/actionCenter/ExpandableChoiceButton.qml, wifi/WWifiNetworkItem.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WChoiceButton {
    id: root

    property alias sign: place.data
    property string name
    property string status
    property alias beside: head.data
    property Component inside
    property bool shown: root.expanded
    readonly property alias insideItem: inner.item
    property bool busy: false
    property bool expanded: false
    property var list: null
    property real gap: 12
    property real room: 8

    checked: root.expanded
    clip: true
    horizontalPadding: 12
    verticalPadding: 6
    animateChoiceHighlight: false

    Behavior on implicitHeight {
        Move {}
    }

    onExpandedChanged: {
        if (root.expanded)
            root.list?.closeOthers(root);
    }

    onClicked: root.expanded = !root.expanded

    contentItem: RowLayout {
        spacing: root.gap

        Item {
            id: place

            Layout.topMargin: root.room + 10 - implicitHeight / 2
            Layout.bottomMargin: 5
            Layout.alignment: Qt.AlignTop
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            Layout.bottomMargin: root.expanded ? 6 : 0
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                id: head

                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.topMargin: root.status === "" ? root.room : 0
                    Layout.bottomMargin: Layout.topMargin
                    Layout.fillWidth: true
                    spacing: 0

                    WText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Looks.font.pixelSize.large
                        text: root.name
                    }

                    WText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Looks.font.pixelSize.large
                        color: Looks.colors.subfg
                        visible: text !== ""
                        text: root.status
                    }
                }
            }

            FadeLoader {
                Layout.topMargin: 8
                Layout.fillWidth: true
                shown: root.busy
                visible: root.busy
                sourceComponent: WIndeterminateProgressBar {}
            }

            Loader {
                id: inner

                Layout.fillWidth: true
                active: root.shown
                visible: active
                sourceComponent: root.inside
            }
        }
    }
}
