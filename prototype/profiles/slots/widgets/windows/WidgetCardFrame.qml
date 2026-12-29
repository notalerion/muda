// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: cardFrame

    property var services: Looks.services
    property string title: ""
    property string subtitle: ""
    property bool titleChevron: false
    property string iconName: ""
    property string iconSource: ""
    property string appIconName: ""
    property bool iconFilled: false
    property color cardColorTop: Looks.colors.bg2
    property color cardColorBottom: Looks.colors.bg2
    property color cardBorderColor: Looks.colors.bg2Border
    property color fgColor: Looks.colors.fg
    property color subfgColor: Looks.colors.subfg
    property color iconColor: cardFrame.subfgColor
    property Item headerAction: null
    property bool showMoreButton: true
    property bool canResizeCard: true
    property bool compactCard: false
    default property alias body: bodyColumn.data

    signal hideRequested()

    readonly property var tr: text => cardFrame.services?.i18n ? cardFrame.services.i18n.tr(text) : String(text)

    implicitWidth: 315
    implicitHeight: outerColumn.implicitHeight + 32

    Rectangle {
        anchors.fill: parent
        radius: Looks.radius.xLarge
        gradient: Gradient {
            GradientStop { position: 0.0; color: cardFrame.cardColorTop }
            GradientStop { position: 1.0; color: cardFrame.cardColorBottom }
        }
        border {
            width: 1
            color: cardFrame.cardBorderColor
        }
    }

    ColumnLayout {
        id: outerColumn

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: 18
            rightMargin: 18
            topMargin: 16
            bottomMargin: 16
        }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: cardFrame.title !== ""
                || cardFrame.iconSource !== ""
                || cardFrame.appIconName !== ""
                || cardFrame.iconName !== ""
                || cardFrame.headerAction !== null
                || cardFrame.showMoreButton

            Image {
                visible: cardFrame.iconSource !== ""
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                asynchronous: true
                cache: true
                source: cardFrame.iconSource
                sourceSize: Qt.size(36, 36)
                fillMode: Image.PreserveAspectFit
            }

            WAppIcon {
                visible: cardFrame.iconSource === "" && cardFrame.appIconName !== ""
                Layout.alignment: Qt.AlignVCenter
                iconName: cardFrame.appIconName
                implicitSize: 18
                tryCustomIcon: false
            }

            FluentIcon {
                visible: cardFrame.iconSource === "" && cardFrame.appIconName === "" && cardFrame.iconName !== ""
                Layout.alignment: Qt.AlignVCenter
                icon: cardFrame.iconName
                filled: cardFrame.iconFilled
                implicitSize: 17
                color: cardFrame.iconColor
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                WText {
                    Layout.fillWidth: !cardFrame.titleChevron
                    Layout.maximumWidth: cardFrame.titleChevron ? 190 : -1
                    Layout.alignment: Qt.AlignVCenter
                    elide: Text.ElideRight
                    text: cardFrame.title
                    font.pixelSize: Looks.font.pixelSize.large
                    font.weight: Looks.font.weight.strong
                    color: cardFrame.fgColor
                }

                FluentIcon {
                    visible: cardFrame.titleChevron
                    Layout.alignment: Qt.AlignVCenter
                    icon: "chevron-right"
                    implicitSize: 12
                    color: cardFrame.subfgColor
                }

                Item {
                    visible: cardFrame.titleChevron
                    Layout.fillWidth: true
                }
            }

            WText {
                visible: cardFrame.subtitle !== ""
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                text: cardFrame.subtitle
                font.pixelSize: Looks.font.pixelSize.normal
                color: cardFrame.subfgColor
            }

            Item {
                visible: cardFrame.headerAction !== null
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: cardFrame.headerAction ? cardFrame.headerAction.implicitWidth : 0
                implicitHeight: cardFrame.headerAction ? cardFrame.headerAction.implicitHeight : 0
                children: cardFrame.headerAction ? [cardFrame.headerAction] : []
            }

            WBorderlessButton {
                id: moreBtn

                visible: cardFrame.showMoreButton
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 28
                implicitHeight: 28
                horizontalPadding: 0
                verticalPadding: 0
                radius: Looks.radius.medium
                colBackgroundHover: ColorUtils.transparentize(cardFrame.fgColor, 0.90)
                colBackgroundActive: ColorUtils.transparentize(cardFrame.fgColor, 0.84)
                onClicked: {
                    if (cardMenu.visible)
                        cardMenu.close();
                    else
                        cardMenu.popup(moreBtn, 0, moreBtn.height);
                }

                contentItem: Item {
                    FluentIcon {
                        anchors.centerIn: parent
                        icon: "more"
                        implicitSize: 16
                        color: cardFrame.subfgColor
                    }
                }

                WToolTip {
                    text: cardFrame.tr("More options")
                    visible: moreBtn.hovered && !cardMenu.visible
                }
            }
        }

        ColumnLayout {
            id: bodyColumn

            Layout.fillWidth: true
            spacing: 12
        }
    }

    WMenu {
        id: cardMenu

        downDirection: true
        hasIcons: true

        Action {
            enabled: cardFrame.canResizeCard
            icon.name: cardFrame.canResizeCard && cardFrame.compactCard ? "checkmark" : ""
            text: cardFrame.tr("Small")
            onTriggered: cardFrame.compactCard = true
        }

        Action {
            enabled: cardFrame.canResizeCard
            icon.name: cardFrame.canResizeCard && !cardFrame.compactCard ? "checkmark" : ""
            text: cardFrame.tr("Medium")
            onTriggered: cardFrame.compactCard = false
        }

        Action {
            icon.name: "pin-off"
            text: cardFrame.tr("Hide widget")
            onTriggered: cardFrame.hideRequested()
        }
    }
}
