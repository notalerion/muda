import QtQuick
import Caelestia
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.Shaders
import Caelestia.State

Item {
    id: root

    readonly property transitionShader shader: {
        CUtils.dependency(Config.background.wallpaperTransition);
        let transition = CUtils.enumToString(Config.background, "wallpaperTransition");
        if (!transition)
            return Shaders.crossfade;

        transition = transition[0].toLowerCase() + transition.slice(1);
        return Shaders[transition] ?? Shaders.crossfade;
    }

    property string source: Wallpapers.current
    property string screenName
    property bool playing: true
    property ShaderEffectSource currentCapture: capture1
    property Item transitionFrom: null
    property real transitionProgress: 1
    readonly property bool arrived: live.ready && live.source === root.source

    onSourceChanged: {
        transitionAnim.stop();

        if (transitionProgress < 1 && transitionLoader.item) {
            currentCapture = currentCapture === capture1 ? capture2 : capture1;
            currentCapture.sourceItem = transitionLoader.item;
        } else {
            currentCapture.sourceItem = live;
        }

        currentCapture.textureSize = Qt.size(0, 0);
        currentCapture.visible = true;
        currentCapture.scheduleUpdate();
    }

    onTransitionProgressChanged: {
        if (transitionProgress >= 1) {
            transitionFrom = null;
            capture1.sourceItem = null;
            capture1.textureSize = Qt.size(1, 1);
            capture2.sourceItem = null;
            capture2.textureSize = Qt.size(1, 1);
        }
    }

    Component.onCompleted: live.source = source

    NumberAnimation on transitionProgress {
        id: transitionAnim

        running: false
        duration: root.shader.duration * Tokens.anim.durations.scale
        easing: root.shader.easing
        to: 1
    }

    ShaderEffectSource {
        id: capture1

        anchors.fill: parent
        textureSize: Qt.size(1, 1)
        live: false
        visible: false

        onScheduledUpdateCompleted: {
            visible = false;
            root.transitionFrom = this;
            root.transitionProgress = 0;
            live.source = root.source;
            if (live.ready)
                transitionAnim.start();
        }
    }

    ShaderEffectSource {
        id: capture2

        anchors.fill: parent
        textureSize: Qt.size(1, 1)
        live: false
        visible: false

        onScheduledUpdateCompleted: {
            visible = false;
            root.transitionFrom = this;
            root.transitionProgress = 0;
            live.source = root.source;
            if (live.ready)
                transitionAnim.start();
        }
    }

    FittedVisual {
        id: live

        anchors.fill: parent
        screenName: root.screenName
        playing: PersistentState.wallpaperPlaying && root.playing
        unloadDelay: 10000
        animate: false
        layer.enabled: root.transitionProgress < 1

        onReadyChanged: {
            if (ready && source === root.source)
                transitionAnim.start();
        }
    }

    Loader {
        id: transitionLoader

        anchors.fill: parent
        active: root.transitionProgress < 1

        sourceComponent: ShaderEffect {
            property Item from: root.transitionFrom
            property Item to: live
            property real progress: root.transitionProgress

            anchors.fill: parent
            vertexShader: Shaders.passthrough
            fragmentShader: root.shader.url
        }
    }
}
