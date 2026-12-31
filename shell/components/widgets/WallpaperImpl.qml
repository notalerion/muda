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
    property ShaderEffectSource coming: null
    property ShaderEffectSource transitionFrom: null
    property real transitionProgress: 1
    readonly property bool arrived: live.ready && live.source === root.source

    onSourceChanged: {
        transitionAnim.stop();

        coming?.destroy();
        coming = copy.createObject(root, {
            sourceItem: transitionProgress < 1 && transitionLoader.item ? transitionLoader.item : live
        });
        coming.scheduleUpdate();
    }

    function swap(next: ShaderEffectSource): void {
        const last = transitionFrom;
        transitionFrom = next;
        if (last) {
            last.parent = null;
            last.destroy();
        }
    }

    function changeFrom(old: ShaderEffectSource): void {
        coming = null;
        swap(old);
        transitionProgress = 0;
        live.source = source;
        if (live.ready)
            transitionAnim.start();
    }

    Component.onCompleted: live.source = source

    NumberAnimation on transitionProgress {
        id: transitionAnim

        running: false
        duration: root.shader.duration * Tokens.anim.durations.scale
        easing: root.shader.easing
        to: 1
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
                root.swap(null);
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
