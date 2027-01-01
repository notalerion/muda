// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: root

    required property string icon
    property bool filled: false
    property bool isMask: true
    property alias monochrome: root.isMask
    property int implicitSize: 20
    property color color: Looks.colors.fg
    property string fallback: root.icon
    property bool useFallback: false
    property bool noFilled: false
    // Draws the glyph of Windows' own icon font at this size when the owner has it (Glyphs). The free
    // icons leave an empty edge of a tenth that those glyphs do not have, so they are drawn larger
    property bool genuine: false
    readonly property string glyph: root.genuine ? Glyphs.text(root.icon, root.filled) : ""
    property url source: {
        if (root.icon === "" || root.glyph !== "")
            return "";
        // An app already answered with its picture
        if (root.icon.includes("/"))
            return root.icon;
        if (root.useFallback)
            return Looks.services?.apps?.iconNamed(root.fallback) ?? "";
        return `${Looks.iconsPath}/${root.icon}${root.filled && !root.noFilled ? "-filled" : ""}.svg`;
    }

    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize

    onIconChanged: {
        root.useFallback = false;
        root.noFilled = false;
    }
    onFilledChanged: {
        root.useFallback = false;
        root.noFilled = false;
    }

    Image {
        id: img

        anchors.fill: parent
        anchors.margins: root.genuine ? -Math.round(root.implicitSize / 8) : 0
        source: root.source
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: !root.isMask && root.glyph === ""
        sourceSize: {
            // qmllint disable missing-property
            const dpr = root.QsWindow.window?.devicePixelRatio ?? 1;
            // qmllint enable missing-property
            return Qt.size(Math.max(1, Math.round(width * dpr)), Math.max(1, Math.round(height * dpr)));
        }
        onStatusChanged: {
            if (status !== Image.Error)
                return;
            if (root.filled && !root.noFilled)
                root.noFilled = true;
            else if (!root.useFallback && root.fallback !== "")
                root.useFallback = true;
        }
    }

    Loader {
        anchors.centerIn: parent
        sourceComponent: root.glyph !== "" ? letter : root.isMask && img.status === Image.Ready ? tint : null
    }

    Component {
        id: letter

        Text {
            text: root.glyph
            color: root.color
            renderType: Text.NativeRendering
            font.family: Glyphs.family
            font.pixelSize: root.implicitSize
        }
    }

    Component {
        id: tint

        MultiEffect {
            width: img.width
            height: img.height
            source: img
            brightness: 1
            colorization: 1
            colorizationColor: root.color
        }
    }
}
