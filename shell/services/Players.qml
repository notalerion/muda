pragma Singleton

import QtQml
import Quickshell
import Quickshell.Services.Mpris
import Caelestia
import Caelestia.Config
import Caelestia.I18n

Singleton {
    id: root

    readonly property list<MprisPlayer> list: Mpris.players.values
    readonly property var ranked: [...turns.instances].sort(byTurn)
    readonly property var holder: ranked.find(t => t.modelData === manualActive) ?? ranked[0] ?? null
    readonly property var beginner: holder?.playing || holder?.steady ? null : ranked.find(t => t.playing && !t.steady && (t.here || !holder.here)) ?? null
    readonly property MprisPlayer active: (beginner ?? holder)?.modelData ?? null
    property alias manualActive: props.manualActive

    // Somebody went to another place in the song
    signal moved()

    readonly property bool playing: root.active?.isPlaying ?? false
    readonly property string title: root.active?.trackTitle ?? ""
    readonly property bool there: root.playing || root.title !== ""
    readonly property string artist: root.active?.trackArtist ?? ""
    readonly property string artUrl: root.getArtUrl(root.active)
    readonly property string identity: root.getIdentity(root.active)
    readonly property bool canNext: root.active?.canGoNext ?? false
    readonly property bool canPrevious: root.active?.canGoPrevious ?? false
    // Seconds; 0 when the program does not tell
    readonly property real length: root.active?.lengthSupported ? root.active.length : 0
    readonly property var stopAfter: StopAfter

    // Dedup key for progressive metadata (e.g. mpv-mpris/yt-dlp player fills title then artist later).
    property string lastNowPlayingKey: ""

    function getIdentity(player: MprisPlayer): string {
        if (!player)
            return "";
        const alias = GlobalConfig.services.playerAliases.values.find(a => a.from === player.identity);
        return alias?.to ?? player.identity;
    }

    function isHere(player: MprisPlayer): bool {
        return !player?.dbusName.includes("kdeconnect");
    }

    function byTurn(a: var, b: var): int {
        const preferred = t => getIdentity(t.modelData) === GlobalConfig.services.defaultPlayer;
        return b.here - a.here || b.steady - a.steady || b.since - a.since || preferred(b) - preferred(a) || list.indexOf(a.modelData) - list.indexOf(b.modelData);
    }

    function dropChoiceFor(player: MprisPlayer): void {
        if (player !== manualActive && (isHere(player) || !isHere(manualActive)))
            manualActive = null;
    }

    function getArtUrl(player: MprisPlayer): string {
        if (!player)
            return "";
        const own = String(player.trackArtUrl ?? "");
        const mayAsk = Internet.may("covers");
        if (own !== "")
            return mayAsk || !/^https?:/.test(own) ? own : "";
        if (!mayAsk)
            return "";

        const url = player.metadata["xesam:url"] ?? "";
        if (url.startsWith("https://www.youtube.com/watch")) {
            // Fallback for youtube
            const id = url.match(/[?&]v=([\w-]{11})/)?.[1];
            return id ? `https://img.youtube.com/vi/${id}/hqdefault.jpg` : "";
        }
        return "";
    }

    // Quickshell only emits postTrackChanged when trackid/url/title change, so late
    // artist updates (common with mpv-mpris + yt-dlp player) never retrigger it. Watch
    // title/artist too and toast once both are usable.
    function maybeToastNowPlaying(): void {
        if (!GlobalConfig.utilities.toasts.nowPlaying)
            return;

        const player = root.active;
        if (!player)
            return;

        const title = player.trackTitle ?? "";
        const artist = player.trackArtist ?? "";
        if (!title || !artist)
            return;

        const key = `${getIdentity(player)}\0${player.uniqueId}\0${title}\0${artist}`;
        if (key === lastNowPlayingKey)
            return;

        lastNowPlayingKey = key;
        Toaster.toast(Tr.tr("Now playing"), Tr.trCtx("%1 - %2", "track artist and title").arg(artist).arg(title), "music_note");
    }

    readonly property var allowedBy: ({
            play: "canPlay",
            pause: "canPause",
            togglePlaying: "canTogglePlaying",
            previous: "canGoPrevious",
            next: "canGoNext"
        })

    function tell(what: string): void {
        if (active?.[allowedBy[what]])
            active[what]();
    }

    // Seconds. It tells nothing by itself: ask again while it is seen
    function position(): real {
        return root.active?.positionSupported ? root.active.position : 0;
    }

    function playPause(): void {
        root.tell("togglePlaying");
    }

    function next(): void {
        root.tell("next");
    }

    function previous(): void {
        root.tell("previous");
    }

    readonly property var heardHere: list.filter(p => p.isPlaying && isHere(p))

    readonly property alias oneAtATime: onePlays

    // Silence is wanted: nothing goes on by itself afterwards
    function hush(): void {
        onePlays.forget();
        heardHere.filter(p => p.canPause).forEach(p => p.pause());
    }

    readonly property int shortStop: 2000
    property int lastTurn: 0

    function justStarted(): bool {
        return sinceStart.elapsedMs() < root.shortStop + 1000;
    }

    component Turn: Scope {
        id: turn

        required property MprisPlayer modelData
        readonly property bool here: root.isHere(modelData)
        readonly property bool playing: modelData?.isPlaying ?? false
        property bool steady: false
        property int since: 0

        onPlayingChanged: onePlays.turned(turn)

        Timer {
            interval: root.shortStop
            running: turn.playing !== turn.steady
            onTriggered: {
                const found = root.justStarted();
                turn.since = found ? 0 : ++root.lastTurn;
                turn.steady = turn.playing;
                if (!turn.steady)
                    onePlays.stopped(turn);
                if (!turn.steady || found)
                    return;
                root.dropChoiceFor(turn.modelData);
                onePlays.began(turn);
            }
        }
    }

    Variants {
        id: turns

        model: root.list

        Turn {}
    }

    ElapsedTimer {
        id: sinceStart
    }

    HeadphonesOut {
        playing: root.heardHere.length > 0
        onLeft: root.hush()
    }

    OnePlays {
        id: onePlays

        everyTurn: turns.instances
        isEarly: root.justStarted
    }

    onActiveChanged: lastNowPlayingKey = ""

    Connections {
        function onPositionChanged(): void {
            root.moved();
        }

        function onPostTrackChanged(): void {
            root.maybeToastNowPlaying();
        }

        function onTrackTitleChanged(): void {
            root.maybeToastNowPlaying();
        }

        function onTrackArtistChanged(): void {
            root.maybeToastNowPlaying();
        }

        target: root.active
    }

    PersistentProperties {
        id: props

        property MprisPlayer manualActive

        reloadableId: "players"
    }

    InternalIpc.Handler {
        function getActive(prop: string): string {
            const active = root.active;
            return active ? active[prop] ?? "Invalid property" : "No active player";
        }

        function list(): string {
            return root.list.map(p => root.getIdentity(p)).join("\n");
        }

        function play(): void {
            root.tell("play");
        }

        function pause(): void {
            root.tell("pause");
        }

        function playPause(): void {
            root.playPause();
        }

        function previous(): void {
            root.previous();
        }

        function next(): void {
            root.next();
        }

        function stop(): void {
            root.active?.stop();
        }

        target: "mpris"
    }
}
