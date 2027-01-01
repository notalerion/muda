pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.services

Scope {
    id: root

    readonly property real volume: Audio.volume
    readonly property bool muted: Audio.muted
    readonly property real loudest: Audio.loudest
    readonly property real micVolume: Audio.sourceVolume
    readonly property bool micMuted: Audio.sourceMuted

    readonly property var sinks: [...outputs.instances]
    readonly property var sources: [...inputs.instances]
    readonly property var streams: [...programs.instances]
    readonly property var players: root.streams.filter(s => s.plays)

    readonly property var listeners: Pipewire.linkGroups.values.filter(g => g.target?.isStream && !g.target.name.startsWith("muda-clean")).map(link => ({
                link,
                program: root.programOf(link.target),
                microphone: root.deviceBehind(link.source)
            })).filter(l => l.microphone?.output === false)

    function sendLoudest(): void {
        Hypr.extras.message(`eval _G._muda_loudest = ${root.loudest}`);
    }

    Component.onCompleted: {
        root.sendLoudest();
        Sent.hold("loudest", root.sendLoudest);
    }
    onLoudestChanged: root.sendLoudest()

    component Level: QtObject {
        required property PwNode modelData
        readonly property real volume: modelData?.audio?.volume ?? 0
        readonly property bool muted: Boolean(modelData?.audio?.muted)

        function setVolume(v: var): void {
            Audio.setStreamVolume(modelData, Number(v) || 0);
        }

        function toggleMute(): void {
            Audio.setStreamMuted(modelData, !muted);
        }
    }

    component Device: Level {
        readonly property string id: String(modelData?.name ?? "")
        readonly property string name: Audio.deviceName(modelData)
        readonly property bool output: Boolean(modelData?.isSink)
        readonly property bool isDefault: modelData !== null && modelData === (output ? Audio.sink : Audio.source)

        function use(): void {
            if (output)
                Audio.setAudioSink(modelData);
            else
                Audio.setAudioSource(modelData);
        }
    }

    Variants {
        id: outputs

        model: Audio.sinks

        Device {}
    }

    Variants {
        id: inputs

        model: Audio.sources

        Device {}
    }

    Variants {
        id: programs

        model: Audio.streams

        Level {
            readonly property string id: String(modelData?.id ?? "")
            readonly property string name: Audio.getStreamName(modelData)
            readonly property string iconName: Audio.getStreamIcon(modelData)
            readonly property bool plays: modelData?.type === PwNodeType.AudioOutStream
        }
    }

    function device(id: string): var {
        return root.sinks.find(d => d.id === id) ?? root.sources.find(d => d.id === id) ?? null;
    }

    // A filter of ours stands for the device it works for
    function deviceBehind(node: var): var {
        return root.device(String(node?.name ?? "").replace(/^muda-(eq|both|clean)\./, ""));
    }

    function programOf(stream: var): string {
        return String(stream.properties["application.process.id"] ?? stream.name);
    }

    function devicesFor(stream: var): var {
        return stream?.plays === false ? root.sources : root.sinks;
    }

    function choices(devices: var): var {
        return devices.map(d => ({ text: d.name, value: d.id }));
    }

    function setVolume(v) {
        Audio.setVolume(Number(v) || 0);
    }

    function stepVolume(amount: real): void {
        Audio.stepVolume(amount);
    }

    function toggleMute() {
        Audio.setStreamMuted(Audio.sink, !Audio.muted);
    }

    function setMicVolume(v) {
        Audio.setSourceVolume(Number(v) || 0);
    }

    function toggleMicMute() {
        Audio.setStreamMuted(Audio.source, !Audio.sourceMuted);
    }

    function setSink(id) {
        root.sinks.find(d => d.id === id)?.use();
    }

    function setSource(id) {
        root.sources.find(d => d.id === id)?.use();
    }
}
