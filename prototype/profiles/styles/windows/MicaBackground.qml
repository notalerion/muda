// SPDX-License-Identifier: GPL-3.0-or-later
//
// Windows 11 Mica backdrop surface.
// Displays a pre-baked wallpaper texture (baked once per wallpaper/output/mode/kind
// by tools/mica-bake using WinUI 3 MicaController Base / BaseAlt defaults) supplied
// via services.wallpaper.micaFor(...) or the micaSource property.
// Falls back immediately to the exact plain WinUI 3 color when unfocused,
// transparency is off, battery saver is active, or no baked texture is available
// (zero live blur cost, 0 Hz idle).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Rectangle {
    id: root

    property bool focused: true
    property string kind: "base" // "base" | "alt"
    property string screenName: ""
    property int screenWidth: 1920
    property int screenHeight: 1080
    property real windowX: 0
    property real windowY: 0
    property string micaSource: ""

    readonly property string resolvedSource: {
        if (root.micaSource !== "")
            return root.micaSource;
        const svc = Looks.services?.wallpaper;
        if (!svc || typeof svc.micaFor !== "function")
            return "";
        return String(svc.micaFor(root.screenName, Looks.dark ? "dark" : "light", root.kind) ?? "");
    }

    readonly property bool wantsMica: Looks.windowClear === 0
        && Looks.effectiveTransparency
        && root.resolvedSource !== ""

    readonly property bool activeMica: root.focused && root.wantsMica
        && micaImg.status === Image.Ready

    readonly property color fallbackColor: root.kind === "alt"
        ? Looks.colors.micaAltFallback
        : Looks.colors.micaBaseFallback

    color: Qt.alpha(root.fallbackColor, 1 - Looks.windowClear)
    clip: true

    // Desktop-aligned crop of the pre-baked Mica image (no live blur pass).
    Image {
        id: micaImg

        // qmllint disable missing-property
        readonly property real dpr: root.QsWindow.window?.devicePixelRatio ?? 1
        // qmllint enable missing-property

        visible: root.activeMica
        x: -root.windowX
        y: -root.windowY
        width: Math.max(root.width, root.screenWidth)
        height: Math.max(root.height, root.screenHeight)
        source: root.wantsMica ? root.resolvedSource : ""
        sourceSize: Qt.size(Math.max(1, Math.round(width * dpr)), Math.max(1, Math.round(height * dpr)))
        fillMode: Image.Stretch
        smooth: true
        asynchronous: true
        cache: false
    }
    // "Tint of windows and panels": the baked picture is grey, so the tint goes over it
    Rectangle {
        anchors.fill: parent
        visible: root.activeMica && Looks.tint > 0
        color: root.fallbackColor
        opacity: 0.85 * Looks.tint / 100
    }
}
