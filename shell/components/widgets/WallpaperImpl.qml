import QtQuick
import Caelestia
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.Shaders
import Caelestia.State
import qs.services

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
    property ShaderEffectSource coming: null
    property ShaderEffectSource transitionFrom: null
    property real transitionProgress: 1
    readonly property bool arrived: live.ready && live.source === root.source
    readonly property bool atRest: live.ready && transitionProgress === 1
    property int framesLeft: 0

    onSourceChanged: change()

    // Qt frees what a change leaves behind, and the bytes it gave to the graphics card, only when the next frame begins, and a
    // still wallpaper draws none: https://github.com/qt/qtbase/blob/v6.12.1/src/gui/rhi/qrhigles2.cpp, beginFrame
    onAtRestChanged: {
        root.framesLeft = root.atRest ? 3 : 0;
        root.Window.window?.update();
    }

    Connections {
        target: root.framesLeft > 0 ? root.Window.window : null

        function onFrameSwapped(): void {
            root.framesLeft -= 1;
            if (root.framesLeft > 0)
                root.Window.window.update();
        }
    }

    // Never a copy of the effect that shows a copy: the two hold each other's window and Qt hangs when a screen goes.
    // https://github.com/qt/qtdeclarative/blob/v6.12.1/src/quick/items/qquickitem.cpp (derefWindow)
    function change(): void {
        if (coming || transitionAnim.running || live.source === source)
            return;
        if (transitionProgress < 1) {
            load();
            return;
        }
        coming = copy.createObject(root, {
            sourceItem: live
        });
        coming.scheduleUpdate();
    }

    function load(): void {
        live.source = source;
        if (live.ready)
            transitionAnim.start();
    }

    function changeFrom(old: ShaderEffectSource): void {
        coming = null;
        transitionFrom = old;
        transitionProgress = 0;
        load();
    }

    function dropCopy(): void {
        const last = transitionFrom;
        transitionFrom = null;
        if (last) {
            last.parent = null;
            last.destroy();
        }
    }

    Component.onCompleted: live.source = source

    NumberAnimation on transitionProgress {
        id: transitionAnim

        running: false
        duration: root.shader.duration * Saver.motion
        easing: root.shader.easing
        to: 1
        onFinished: root.change()
    }

    Component {
        id: copy

        ShaderEffectSource {
            id: taken

            anchors.fill: parent
            z: -1
            live: false

            onScheduledUpdateCompleted: {
                visible = false;
                root.changeFrom(taken);
            }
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
        onItemChanged: {
            if (!item)
                root.dropCopy();
        }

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
