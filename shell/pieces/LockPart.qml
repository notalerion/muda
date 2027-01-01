// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/lock, where windows and nothing had each their own
// What stands on a lock screen, without a look: who has the keys, whether it waits or was wrong, time, weather, song. The
// engine owns WlSessionLock, PAM and the built-in way in (shell/profiles/LockHost.qml); a style draws `view` and calls sendIn.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    // The drawn sign-in: takeFocus(), hasKeys; menuOpen while a menu of its own has the keys
    required property Item view

    readonly property var session: root.services.session
    readonly property bool busy: Boolean(root.session?.busy)
    readonly property string error: String(root.session?.error ?? "")
    readonly property string keyWords: [root.session?.keyAsks ? root.tr("Touch your security key") : "", root.services.inputs?.laptopKeysWayBack ?? ""].filter(Boolean).join("\n")
    readonly property bool onMain: !root.screen || !root.services.displays?.main || root.services.displays.main === root.screen.name

    readonly property var locale: root.services.i18n?.locale ? Qt.locale(root.services.i18n.locale) : Qt.locale()
    readonly property var reserve: root.services.power?.reserve?.on ? root.services.power.reserve : null

    // { temp, number, unit, city, description, icon }, null: not known
    readonly property var weather: {
        const now = root.services.weather;
        const parts = /^\s*(-?[\d.,]+)\s*(.*)$/.exec(String(now?.temp ?? ""));
        return parts && { temp: now.temp, number: parts[1], unit: parts[2], city: now.city, description: now.description, icon: now.icon };
    }
    // { title, artist, cover, playing }, null: nothing plays
    readonly property var song: {
        const now = root.services.media;
        const title = String(now?.title ?? "").trim();
        return title === "" ? null : { title: title, artist: String(now.artist ?? "").trim(), cover: String(now.artUrl ?? ""), playing: Boolean(now.playing) };
    }

    function tr(text: string): string {
        return root.services.i18n?.tr(text) || text;
    }

    function timeOf(date: date): string {
        return `${root.services.clock.hour(date)}:${Qt.formatTime(date, "mm")}`;
    }

    function sendIn(password: string): void {
        root.session.authenticate(password);
    }

    // The keys come back after sleep or a new keyboard, but are never taken from the lock of another screen
    readonly property bool canTakeFocus: root.visible && root.committed && !root.busy && root.view?.menuOpen !== true && Window.window !== null
        && (Window.active || Qt.application.state !== Qt.ApplicationActive)
    readonly property bool lacksFocus: root.canTakeFocus && root.view?.hasKeys === false
    readonly property bool windowActive: Window.active
    property int focusTries: 0

    function ensureFocus(): void {
        root.focusTries = 0;
        if (root.lacksFocus)
            root.view.takeFocus();
    }

    onCanTakeFocusChanged: root.ensureFocus()
    onWindowActiveChanged: root.ensureFocus()
    onLacksFocusChanged: Qt.callLater(root.ensureFocus)
    Component.onCompleted: root.ensureFocus()

    Timer {
        interval: 200
        repeat: true
        running: root.lacksFocus && root.focusTries < 15
        onTriggered: {
            root.focusTries += 1;
            root.view.takeFocus();
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.ensureFocus();
        }
    }
}
