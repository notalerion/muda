pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services

Singleton {
    id: root

    property string previousSink: ""
    property string previousSource: ""
    // { name of the node: what it is called in Muda }, once that is known: soundNames.qml
    property var names: ({})

    property list<PwNode> sinks: []
    property list<PwNode> sources: []
    property list<PwNode> streams: []
    // Nodes of our own filters, which are no device and no program: [{ name, id }]
    property var filters: []
    // The outputs that play together with the default one: together.qml
    property var alongside: []

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    readonly property real loudest: Math.max(0.1, GlobalConfig.services.maxVolume)
    property real ceiling: 1

    readonly property bool muted: !!sink?.audio?.muted
    readonly property real volume: sink?.audio?.volume ?? 0

    readonly property bool sourceMuted: !!source?.audio?.muted
    readonly property real sourceVolume: source?.audio?.volume ?? 0

    readonly property alias cava: cava
    readonly property alias beatTracker: beatTracker

    function setVolume(newVolume: real): void {
        setStreamVolume(sink, newVolume);
    }

    function stepVolume(amount: real): void {
        setVolume(volume + amount);
        for (const node of alongside)
            setLevel(node, (node?.audio?.volume ?? 0) + amount);
    }

    function incrementVolume(amount: real): void {
        stepVolume(amount || GlobalConfig.services.audioIncrement);
    }

    function decrementVolume(amount: real): void {
        stepVolume(-(amount || GlobalConfig.services.audioIncrement));
    }

    function setSourceVolume(newVolume: real): void {
        setStreamVolume(source, newVolume);
    }

    function incrementSourceVolume(amount: real): void {
        setSourceVolume(sourceVolume + (amount || GlobalConfig.services.audioIncrement));
    }

    function decrementSourceVolume(amount: real): void {
        setSourceVolume(sourceVolume - (amount || GlobalConfig.services.audioIncrement));
    }

    function setAudioSink(newSink: PwNode): void {
        Pipewire.preferredDefaultAudioSink = newSink;
    }

    function setAudioSource(newSource: PwNode): void {
        Pipewire.preferredDefaultAudioSource = newSource;
    }

    function cycleNextAudioOutput(): void {
        if (sinks.length > 0)
            setAudioSink(sinks[(sinks.indexOf(sink) + 1) % sinks.length]);
    }

    function setStreamVolume(stream: PwNode, newVolume: real): void {
        if (stream?.ready && stream?.audio) {
            stream.audio.muted = false;
            setLevel(stream, newVolume);
        }
    }

    function setLevel(stream: PwNode, newVolume: real): void {
        if (stream?.ready && stream?.audio)
            stream.audio.volume = Math.max(0, Math.min(root.loudest, newVolume));
    }

    function lowerTo(end: real): void {
        lowering.stop();
        const loud = Math.max(0, ...levels().map(a => a.volume));
        if (loud < end + 0.005)
            return;
        lowering.from = loud;
        lowering.to = end;
        lowering.start();
    }

    function levels(): var {
        return [...sinks, ...sources, ...streams].filter(n => n?.ready && n.audio).map(n => n.audio);
    }

    function setStreamMuted(stream: PwNode, muted: bool): void {
        if (stream?.ready && stream?.audio) {
            stream.audio.muted = muted;
        }
    }

    function getStreamName(stream: PwNode): string {
        if (!stream)
            return Tr.trCtx("Unknown", "unknown audio stream");
        // Try application name first, then description, then name
        return stream.properties["application.name"] || stream.description || stream.name || Tr.trCtx("Unknown application", "unknown application audio stream");
    }

    function getStreamIcon(stream: PwNode): string {
        const p = stream?.properties ?? {};
        return p["application.icon-name"] || p["application.process.binary"] || p["application.name"] || (p["device.api"] === "bluez5" ? "phone" : stream?.name) || "";
    }

    function keep(name: string, found: var, same = (a, b) => a === b): void {
        const old = root[name];
        if (old.length !== found.length || found.some((node, i) => !same(node, old[i])))
            root[name] = found;
    }

    function refreshNodes(): void {
        const nodes = [...Pipewire.nodes.values];
        const isFilter = n => /^muda-(eq|clean|both)/.test(n.name);
        const others = nodes.filter(n => !isFilter(n));

        keep("sinks", others.filter(n => !n.isStream && n.isSink));
        keep("sources", others.filter(n => !n.isStream && !n.isSink && n.audio));
        keep("streams", others.filter(n => n.isStream && n.audio));
        keep("filters", nodes.filter(isFilter).map(n => ({
                    name: n.name,
                    id: n.id
                })), (a, b) => a.id === b.id && a.name === b.name);
    }

    function deviceName(node: PwNode): string {
        return root.names[node?.name] || node?.description || node?.name || Tr.trCtx("Unknown device", "unknown audio device");
    }

    onLoudestChanged: root.lowerTo(Math.max(1, root.loudest))
    onCeilingChanged: {
        for (const audio of root.levels().filter(a => a.volume > root.ceiling))
            audio.volume = root.ceiling;
    }

    NumberAnimation {
        id: lowering

        target: root
        property: "ceiling"
        duration: 600
    }

    function tellNewSink(): void {
        if (!sink?.ready || !names[sink.name])
            return;
        if (previousSink && previousSink !== sink.name && GlobalConfig.utilities.toasts.audioOutputChanged)
            Toaster.toast(Tr.tr("Audio output changed"), Tr.tr("Now using: %1").arg(deviceName(sink)), "volume_up");
        previousSink = sink.name;
    }

    function tellNewSource(): void {
        if (!source?.ready || !names[source.name])
            return;
        if (previousSource && previousSource !== source.name && GlobalConfig.utilities.toasts.audioInputChanged)
            Toaster.toast(Tr.tr("Audio input changed"), Tr.tr("Now using: %1").arg(deviceName(source)), "mic");
        previousSource = source.name;
    }

    onSinkChanged: root.tellNewSink()
    onSourceChanged: root.tellNewSource()
    onNamesChanged: {
        root.tellNewSink();
        root.tellNewSource();
    }

    // Populate immediately: Pipewire.nodes may already be filled by the time this
    // lazily-loaded singleton is created, so onValuesChanged would never fire.
    Component.onCompleted: refreshNodes()

    Connections {
        function onValuesChanged(): void {
            root.refreshNodes();
        }

        target: Pipewire.nodes
    }

    // Always track the current defaults so volume/mute bind even if the lists
    // momentarily lag behind the default node.
    PwObjectTracker {
        objects: [...new Set([root.sink, root.source, ...root.sinks, ...root.sources, ...root.streams])].filter(n => n)
    }

    CavaProvider {
        id: cava

        bars: GlobalConfig.services.visualiserBars
    }

    BeatTracker {
        id: beatTracker
    }

    InternalIpc.Handler {
        function cycleOutput(): void {
            root.cycleNextAudioOutput();
        }

        target: "audio"
    }
}
