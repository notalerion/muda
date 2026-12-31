// SPDX-License-Identifier: GPL-3.0-or-later
// Lock content only: the engine owns WlSessionLock and PAM. What it looks like is in Gauge.qml.
// New: the services of the shell for Gauge.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import "../../../styles/nothing/glyph"

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    property int focusTries: 0
    readonly property int maxFocusTries: 15

    readonly property bool busy: Boolean(root.services?.session?.busy)

    // Recover keyboard focus after s2idle or keyboard hotplug without stealing focus from another monitor's active lock surface.
    readonly property var hostWindow: Window.window
    readonly property var qtApp: Qt.application
    readonly property bool winActive: Window.active
    // Clock and password on the main screen only; elsewhere nothing, until a key or a click there
    readonly property bool asks: !root.screen || !root.services?.displays?.main || root.services.displays.main === root.screen.name || view.used || view.hasError
    readonly property bool canTakeFocus: root.visible
        && root.committed
        && !root.busy
        && root.hostWindow !== null
        && (root.winActive || root.qtApp?.state !== Qt.ApplicationActive)
    readonly property bool lacksFocus: root.canTakeFocus && !view.hasKeys

    readonly property string formattedDate: {
        const d = root.services?.clock?.date;
        if (d) {
            const locName = String(root.services?.i18n?.locale ?? "").trim();
            const loc = locName !== "" ? Qt.locale(locName) : Qt.locale();
            return loc.toString(d, "ddd · d MMM");
        }
        return String(root.services?.clock?.dateText ?? "");
    }

    readonly property string contextLine: {
        const parts = [];
        const temp = String(root.services?.weather?.temp ?? "").trim();
        const desc = String(root.services?.weather?.description ?? "").trim();
        const city = String(root.services?.weather?.city ?? "").trim();
        if (temp !== "" && !temp.startsWith("--")) {
            const wLabel = desc !== "" ? `${temp} ${desc}` : (city !== "" ? `${temp} ${city}` : temp);
            parts.push(wLabel);
        }
        return parts.join(" · ");
    }

    readonly property string song: String(root.services?.media?.title ?? "").trim()

    readonly property string localCover: {
        const url = String(root.services?.media?.artUrl ?? "");
        return url.startsWith("file:///") ? url : "";
    }

    readonly property bool canSleep: root.services?.session?.canSuspend === true

    readonly property var facts: [
        `${root.tr("notifications")} · ${root.notifCount}`,
        `${root.tr("network")} · ${root.netLabel}`,
        ...(root.hasBattery ? [`${root.tr("battery")} · ${root.backup ? root.reserve.leftText : `${root.batteryPct}%${root.batteryCharging ? "+" : ""}`}`] : []),
        `${root.tr("lock")} · ${root.busy ? root.tr("checking") : root.tr("ready")}`
    ]

    readonly property int notifCount: Math.max(0, Number(root.services?.notifications?.count ?? 0))
    readonly property bool hasBattery: Boolean(root.services?.power?.hasBattery)
    readonly property int batteryPct: Math.max(0, Math.min(100, Number(root.services?.power?.batteryPercent ?? 100)))
    readonly property bool batteryCharging: Boolean(root.services?.power?.charging)
    readonly property var reserve: root.services?.power?.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)
    readonly property bool netConnected: Boolean(root.services?.network?.connected)
    // Never reveal network SSID on the lock screen.
    readonly property string netLabel: root.netConnected ? root.tr("online") : root.tr("offline")

    readonly property string userName: {
        const u = String(root.services?.system?.user ?? "").trim();
        return u !== "" ? u : "user";
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function ensureFocus(): void {
        root.focusTries = 0;
        if (root.lacksFocus)
            view.takeFocus();
    }

    anchors.fill: parent
    implicitWidth: 1280
    implicitHeight: 800

    onCanTakeFocusChanged: root.ensureFocus()
    onWinActiveChanged: root.ensureFocus()
    onLacksFocusChanged: Qt.callLater(root.ensureFocus)
    Component.onCompleted: root.ensureFocus()

    Timer {
        interval: 200
        repeat: true
        running: root.lacksFocus && root.focusTries < root.maxFocusTries
        onTriggered: {
            root.focusTries += 1;
            view.takeFocus();
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.ensureFocus();
        }
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    SystemClock {
        id: clock

        enabled: root.visible && root.asks
        precision: SystemClock.Seconds
    }

    Gauge {
        id: view

        anchors.fill: parent
        focus: true
        look: Theme
        shown: root.asks
        tr: root.tr
        title: root.tr("locked")
        verb: root.tr("unlock")
        prompt: root.tr("enter to unlock")
        spaceWakes: true

        time: `${Theme.hh(clock.date)}:${Qt.formatTime(clock.date, "mm")}`
        sixtieth: clock.date.getSeconds()
        date: root.formattedDate
        name: root.userName
        busy: root.busy
        error: String(root.services?.session?.error ?? "")
        keyboard: root.services?.layouts?.active?.mark ?? ""
        facts: root.facts
        dial: [root.contextLine]
        lamps: [["caps", root.services?.system?.capsLock === true], ["num", root.services?.system?.numLock === true]]
        power: root.canSleep ? [{ text: root.tr("sleep"), run: () => root.services.session.suspend() }] : []

        onEntered: password => root.services.session.authenticate(password)

        card: Rectangle {
            width: 400
            height: 124
            radius: Theme.corner(30)
            color: Theme.s1
            visible: root.song !== ""

            Art {
                id: cover

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                height: 96
                step: 4
                url: root.localCover
            }

            Column {
                anchors { left: cover.right; leftMargin: 18; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: root.song
                    font { family: Theme.ui; pixelSize: 17; weight: Font.DemiBold }
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: String(root.services?.media?.artist ?? "").trim()
                    font { family: Theme.ui; pixelSize: 13 }
                    color: Theme.grey
                }

                Item {
                    width: 1
                    height: 8
                }

                Controls {
                    size: 22
                    play: 42
                }
            }
        }
    }
}
