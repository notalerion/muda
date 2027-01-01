// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: root

    property color colBackground: ColorUtils.transparentize(Looks.colors.bg1)
    property color colBackgroundHover: Looks.colors.bg2Hover
    property color colBackgroundActive: Looks.colors.bg2Active
    property color colBackgroundToggled: Looks.colors.accent
    property color colBackgroundToggledHover: Looks.colors.accentHover
    property color colBackgroundToggledActive: Looks.colors.accentActive
    property color colForeground: Looks.colors.fg
    property color colForegroundToggled: Looks.colors.accentFg
    property color colForegroundDisabled: ColorUtils.transparentize(Looks.colors.subfg, 0.4)
    property real backgroundOpacity: 1
    property color color: {
        if (!root.enabled)
            return root.colBackground;
        if (root.checked) {
            if (root.down)
                return root.colBackgroundToggledActive;
            if (root.hovered)
                return root.colBackgroundToggledHover;
            return root.colBackgroundToggled;
        }
        if (root.down)
            return root.colBackgroundActive;
        if (root.hovered)
            return root.colBackgroundHover;
        return root.colBackground;
    }
    property color fgColor: {
        if (!root.enabled)
            return root.colForegroundDisabled;
        if (root.checked)
            return root.colForegroundToggled;
        return root.colForeground;
    }
    property int horizontalAlignment: Text.AlignLeft

    font {
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.large
        weight: Looks.font.weight.regular
    }

    signal hoverTimedOut
    property bool shouldShowTooltip: false
    property Timer hoverTimer: Timer {
        running: root.hovered
        interval: 400
        onTriggered: root.hoverTimedOut()
    }
    onHoverTimedOut: root.shouldShowTooltip = true
    onHoveredChanged: {
        if (!root.hovered) {
            root.shouldShowTooltip = false;
            root.hoverTimer.stop();
        }
    }

    property bool monochromeIcon: true
    property real buttonSpacing: 12
    property bool forceShowIcon: false
    property real iconLeftMargin: 0

    property var altAction: () => {}
    property var middleClickAction: () => {}

    property real inset: 0
    topInset: root.inset
    bottomInset: root.inset
    leftInset: root.inset
    rightInset: root.inset
    property real radius: Looks.radius.medium
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomLeftRadius: root.radius
    property real bottomRightRadius: root.radius
    property color borderColor: "transparent"
    property int borderWidth: 0
    horizontalPadding: 10
    verticalPadding: 6
    implicitHeight: contentItem.implicitHeight + verticalPadding * 2 + topInset + bottomInset
    implicitWidth: contentItem.implicitWidth + horizontalPadding * 2 + leftInset + rightInset

    // No id in here and in contentItem: with one Qt builds them also for a button that brings its own,
    // https://doc.qt.io/qt-6/qtquickcontrols-customize.html
    background: Rectangle {
        opacity: root.backgroundOpacity
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        border.color: root.borderColor
        border.width: root.borderWidth
        color: root.color

        Behavior on color {
            ColorFade {}
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        onClicked: event => {
            if (event.button === Qt.RightButton)
                root.altAction();
            else if (event.button === Qt.MiddleButton)
                root.middleClickAction();
        }
    }

    contentItem: RowLayout {
        anchors {
            fill: parent
            margins: root.inset
            leftMargin: root.inset + root.horizontalPadding
            rightMargin: root.inset + root.horizontalPadding
        }
        spacing: root.buttonSpacing

        FluentIcon {
            monochrome: root.monochromeIcon
            implicitSize: 18
            Layout.leftMargin: root.iconLeftMargin
            Layout.fillWidth: false
            Layout.alignment: Qt.AlignVCenter
            icon: root.icon.name
            color: root.fgColor
            visible: root.forceShowIcon || root.icon.name !== ""
        }

        WText {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
            text: root.text
            horizontalAlignment: root.horizontalAlignment
            font: root.font
            color: root.fgColor
        }
    }
}
