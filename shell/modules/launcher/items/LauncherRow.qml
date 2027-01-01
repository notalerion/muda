// From: AppItem.qml, ActionItem.qml, FileItem.qml and SchemeItem.qml, which each had it
// A row of the launcher: a picture, a name with a line under it, and what stands at the end
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components

Item {
    id: root

    property alias name: head
    property alias desc: line.text
    property alias buttons: touch.acceptedButtons
    property alias beside: words.data
    property alias end: back.data
    default property alias picture: front.data

    signal started()
    signal menuAsked(x: real, y: real)

    function launch(): void {
        root.started();
    }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    StateLayer {
        id: touch

        radius: Tokens.rounding.large
        onClicked: event => {
            if (event?.button === Qt.RightButton)
                root.menuAsked(event.x, event.y);
            else
                root.launch();
        }
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        Item {
            id: front

            width: childrenRect.width
            height: parent.height
        }

        Item {
            id: words

            anchors.left: front.right
            anchors.right: back.left
            anchors.leftMargin: Tokens.spacing.medium
            anchors.rightMargin: Tokens.spacing.medium
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: head.implicitHeight + line.implicitHeight

            StyledText {
                id: head

                width: elide === Text.ElideNone ? implicitWidth : parent.width
                font: Tokens.font.body.medium
            }

            StyledText {
                id: line

                anchors.top: head.bottom
                width: parent.width
                font: Tokens.font.body.small
                color: Colours.palette.onSurfaceVariant
                elide: Text.ElideRight
            }
        }

        Item {
            id: back

            anchors.right: parent.right
            width: childrenRect.width
            height: parent.height
        }
    }
}
