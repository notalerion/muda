// SPDX-License-Identifier: GPL-3.0-or-later
// Runtime dot-matrix icon wrapper for muda Nothing panels.
// Use ONLY for runtime icons without an on-disk theme SVG (tray pixmaps,
// notification images, album art) or brief open reveal transitions.
// Idle cost is zero (ShaderEffectSource.live is false unless revealing), and
// if the compiled .qsb shader fails to load, the plain source icon renders as-is.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property url source: ""
    property bool dotEffectEnabled: true
    property real gridSize: 24.0
    property real dotRadius: 0.40
    property real threshold: 0.28
    property bool halftone: false
    property color inkColor: "#f2f2f2"
    property bool revealOnVisible: false
    property int revealDurationMs: 220

    // Optional override for tests or custom shader paths
    property url shaderUrl: Qt.resolvedUrl("../shaders/dotmatrix.frag.qsb")

    readonly property bool shaderReady: root.dotEffectEnabled
        && String(root.shaderUrl) !== ""
        && dotShader.status === ShaderEffect.Compiled
    readonly property bool imageReady: plainImage.status === Image.Ready
    readonly property bool animating: revealAnim.running

    property real revealProgress: 1.0

    implicitWidth: 24
    implicitHeight: 24

    function triggerReveal(): void {
        if (!root.shaderReady || !root.visible) {
            root.revealProgress = 1.0;
            return;
        }
        revealAnim.stop();
        root.revealProgress = 0.0;
        effectSource.scheduleUpdate();
        revealAnim.start();
    }

    onVisibleChanged: {
        if (root.visible && root.revealOnVisible && root.shaderReady)
            root.triggerReveal();
        else if (!root.visible) {
            revealAnim.stop();
            root.revealProgress = 1.0;
        }
    }

    onSourceChanged: {
        if (root.shaderReady)
            effectSource.scheduleUpdate();
    }

    NumberAnimation {
        id: revealAnim
        target: root
        property: "revealProgress"
        from: 0.0
        to: 1.0
        duration: Math.max(60, root.revealDurationMs)
        easing.type: Easing.OutCubic
    }

    Image {
        id: plainImage
        anchors.fill: parent
        source: root.source
        fillMode: Image.PreserveAspectFit
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        smooth: true
        mipmap: true
        sourceSize.width: Math.max(24, Math.ceil(root.width * 2))
        sourceSize.height: Math.max(24, Math.ceil(root.height * 2))
        // Fallback: stay visible whenever shader is disabled, missing, or errored
        visible: !root.shaderReady
        onStatusChanged: {
            if (status === Image.Ready && root.shaderReady)
                effectSource.scheduleUpdate();
        }
    }

    ShaderEffectSource {
        id: effectSource
        sourceItem: plainImage
        live: root.animating
        hideSource: false
        smooth: false
        recursive: false
        textureSize: Qt.size(Math.max(48, Math.ceil(root.width * 2)), Math.max(48, Math.ceil(root.height * 2)))
    }

    ShaderEffect {
        id: dotShader
        anchors.fill: parent
        visible: root.shaderReady && root.imageReady

        property var source: effectSource
        property real gridSize: root.gridSize
        property real dotRadius: root.dotRadius
        property real threshold: root.threshold
        property real reveal: root.revealProgress
        property real halftone: root.halftone ? 1.0 : 0.0
        property color inkColor: root.inkColor

        fragmentShader: root.dotEffectEnabled ? root.shaderUrl : ""
    }
}
