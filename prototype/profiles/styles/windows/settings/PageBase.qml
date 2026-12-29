// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

// Page title; under another page "Parent > Title", where the parent is a link. Back is in the title bar.
Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c5c5c5"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"
    readonly property var nState: root.control?.nState ?? null
    readonly property bool isSubPage: Boolean(root.control?.isSubPage ?? false)
    readonly property int pageIdx: Number(root.nState?.currentPageIdx ?? -1)
    readonly property string rawTitle: String(root.control?.title ?? "")
    readonly property string ownTitle: String(root.kit?.pageTitle(root.pageIdx, root.rawTitle) ?? root.rawTitle)
    readonly property string breadcrumb: root.isSubPage ? root.ownTitle : String(root.kit?.pageBreadcrumb(root.pageIdx) ?? "")
    readonly property string pageTitle: root.isSubPage ? root.rawTitle : root.ownTitle

    implicitWidth: headerRow.implicitWidth
    implicitHeight: 54

    RowLayout {
        id: headerRow

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: -2 // the letter, not its box, stands on the edge of the cards
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -2
        spacing: 14

        Text {
            Layout.maximumWidth: Math.round(root.width * 0.55)
            visible: root.breadcrumb !== ""
            text: root.breadcrumb
            color: upArea.containsMouse ? root.fgColor : root.subfgColor
            font.family: root.fontFamily
            font.pixelSize: 28
            font.weight: Font.DemiBold
            elide: Text.ElideRight

            MouseArea {
                id: upArea

                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (!root.nState)
                        return;
                    root.nState.go(root.isSubPage ? root.pageIdx : root.kit.table.parentOf(root.pageIdx));
                }
            }
        }

        SettingsIcon {
            visible: root.breadcrumb !== ""
            name: "chevron_right"
            size: 16
            color: root.subfgColor
            Layout.topMargin: 4
        }

        Text {
            Layout.fillWidth: true
            text: root.pageTitle
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 28
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    // Thin scroll bar at the edge of the window, wider under the mouse
    Item {
        id: bar

        readonly property var view: root.control?.flickable ?? null
        readonly property real share: bar.view?.visibleArea.heightRatio ?? 1

        x: Number(root.control?.width ?? root.width) + 12
        y: root.implicitHeight
        width: 12
        height: Math.max(0, (bar.view?.height ?? 0) - 8)
        visible: bar.view !== null && bar.share < 1

        Rectangle {
            readonly property real room: bar.height - height

            anchors.right: parent.right
            anchors.rightMargin: 2
            y: Math.max(0, Math.min(room, room * (bar.view?.visibleArea.yPosition ?? 0) / Math.max(0.001, 1 - bar.share)))
            width: barArea.containsMouse || barArea.pressed ? 6 : 2
            height: Math.max(30, bar.height * bar.share)
            radius: width / 2
            color: root.kit?.dark ? "#8bffffff" : "#72000000"

            Behavior on width {
                NumberAnimation {
                    duration: 120
                }
            }
        }

        MouseArea {
            id: barArea

            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true

            function scrollTo(at: real): void {
                const part = Math.max(0, Math.min(1, at / height - bar.share / 2));
                bar.view.contentY = Math.min(part, 1 - bar.share) * bar.view.contentHeight;
            }

            onPressed: mouse => scrollTo(mouse.y)
            onPositionChanged: mouse => {
                if (pressed)
                    scrollTo(mouse.y);
            }
        }
    }
}
