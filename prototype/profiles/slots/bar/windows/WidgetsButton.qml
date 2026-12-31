// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/WidgetsButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

AppButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property bool leftAlignApps: false
    property string openSlot: ""

    // With weather Windows shows icon, temperature and condition; without it only the widgets icon
    readonly property bool hasWeather: root.options?.get("weather") !== false && root.weatherTemp !== "" && !root.weatherTemp.startsWith("--")
    readonly property bool expandedForm: root.hasWeather
    readonly property string weatherName: String(root.services.weather?.icon ?? "")
    readonly property string weatherTemp: String(root.services.weather?.temp ?? "")
    readonly property string weatherPicture: WIcons.weatherPicture(root.weatherName, WIcons.isNight)
    // Windows says Sunny by day and Clear by night
    readonly property string weatherDesc: /clear/.test(root.weatherName) && !WIcons.isNight
        ? root.services.i18n.tr("Sunny")
        : String(root.services.weather?.description ?? "")

    leftInset: root.leftAlignApps ? 2 : 4
    implicitWidth: root.expandedForm
        ? Math.ceil(widgetRow.implicitWidth) + 16 + root.leftInset + root.rightInset
        : root.slotWidth + (root.leftAlignApps ? 0 : 2)
    iconName: "widgets"
    checked: root.openSlot === "widgets"

    onHoveredChanged: root.bus.emit("slot.soon", root.screenName, { slot: "widgets", soon: root.hovered })
    onClicked: root.bus.toggle("widgets", root.screenName)

    onDownChanged: {
        widgetScaleAnim.duration = root.down ? 150 : 200;
        widgetScaleAnim.easing.bezierCurve = root.down
            ? Looks.transition.easing.bezierCurve.easeIn
            : Looks.transition.easing.bezierCurve.easeOut;
        widgetIcon.scale = root.down ? 5 / 6 : 1;
    }

    contentItem: Item {
        anchors {
            verticalCenter: parent.verticalCenter
            left: root.expandedForm ? parent.left : undefined
            horizontalCenter: root.expandedForm ? undefined : parent.horizontalCenter
        }
        implicitHeight: widgetRow.implicitHeight
        implicitWidth: widgetRow.implicitWidth

        Row {
            id: widgetRow

            anchors {
                verticalCenter: parent.verticalCenter
                left: root.expandedForm ? parent.left : undefined
                horizontalCenter: root.expandedForm ? undefined : parent.horizontalCenter
                leftMargin: root.expandedForm ? 8 + root.leftInset : 0
            }
            spacing: 8

            Item {
                id: widgetIcon

                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 24
                implicitHeight: 24

                WAppIcon {
                    anchors.fill: parent
                    visible: !weatherImage.visible
                    iconName: root.visible && !weatherImage.visible ? root.iconName : ""
                }

                Image {
                    id: weatherImage

                    anchors.fill: parent
                    visible: root.hasWeather && root.weatherPicture !== ""
                    source: root.visible && visible ? root.weatherPicture : ""
                    sourceSize: Qt.size(48, 48)
                    asynchronous: true
                    mipmap: true
                }

                Behavior on scale {
                    NumberAnimation {
                        id: widgetScaleAnim

                        easing.type: Easing.BezierSpline
                    }
                }
            }

            Column {
                visible: root.expandedForm
                anchors.verticalCenter: parent.verticalCenter

                WText {
                    height: 16
                    color: root.fg
                    text: root.weatherTemp !== "" ? root.weatherTemp : root.services.i18n.tr("Widgets")
                }

                WText {
                    height: 16
                    visible: root.weatherDesc !== ""
                    text: root.weatherDesc
                    color: root.subfg
                }
            }
        }
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        text: root.services.i18n.tr("Widgets")
        extraVisibleCondition: root.shouldShowTooltip && !root.checked
    }
}
