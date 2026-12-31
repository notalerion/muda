pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.services

QtObject {
    id: root

    property bool active: false

    readonly property real volume: root.active ? Audio.volume : 0
    readonly property bool muted: root.active ? Audio.muted : false
    readonly property real micVolume: root.active ? Audio.sourceVolume : 0
    readonly property bool micMuted: root.active ? Audio.sourceMuted : false

    readonly property var sinks: root.active ? Audio.sinks.map(n => ({
        id: String(n.name ?? ""),
        name: String(n.description || n.name || ""),
        isDefault: n === Audio.sink,
        volume: n.audio?.volume ?? 0,
        muted: Boolean(n.audio?.muted)
    })) : []

    readonly property var sources: root.active ? Audio.sources.map(n => ({
        id: String(n.name ?? ""),
        name: String(n.description || n.name || ""),
        isDefault: n === Audio.source,
        volume: n.audio?.volume ?? 0,
        muted: Boolean(n.audio?.muted)
    })) : []

    readonly property var streams: root.active ? Audio.streams.map(n => ({
        id: String(n.id ?? ""),
        name: Audio.getStreamName(n),
        iconName: Audio.getStreamIcon(n),
        plays: Audio.players.includes(n),
        volume: Audio.getStreamVolume(n),
        muted: Audio.getStreamMuted(n)
    })) : []

    function setVolume(v) {
        Audio.setVolume(Number(v) || 0);
    }

    function toggleMute() {
        if (Audio.sink?.ready && Audio.sink?.audio)
            Audio.sink.audio.muted = !Audio.sink.audio.muted;
    }

    function setMicVolume(v) {
        Audio.setSourceVolume(Number(v) || 0);
    }

    function toggleMicMute() {
        if (Audio.source?.ready && Audio.source?.audio)
            Audio.source.audio.muted = !Audio.source.audio.muted;
    }

    function setSink(id) {
        const target = Audio.sinks.find(n => n.name === id);
        if (target)
            Audio.setAudioSink(target);
    }

    function setSource(id) {
        const target = Audio.sources.find(n => n.name === id);
        if (target)
            Audio.setAudioSource(target);
    }

    // Any device, not only the default one
    function setDeviceVolume(id, v) {
        const audio = [...Audio.sinks, ...Audio.sources].find(n => n.name === id)?.audio;
        if (!audio)
            return;
        audio.muted = false;
        audio.volume = Math.max(0, Math.min(GlobalConfig.services.maxVolume, Number(v) || 0));
    }

    function toggleDeviceMute(id) {
        const audio = [...Audio.sinks, ...Audio.sources].find(n => n.name === id)?.audio;
        if (audio)
            audio.muted = !audio.muted;
    }

    function setStreamVolume(id, v) {
        const target = Audio.streams.find(n => String(n.id) === String(id));
        if (target)
            Audio.setStreamVolume(target, Number(v) || 0);
    }

    function toggleStreamMute(id) {
        const target = Audio.streams.find(n => String(n.id) === String(id));
        if (target)
            Audio.setStreamMuted(target, !Audio.getStreamMuted(target));
    }
}
