// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.services

Scope {
    id: root

    required property string app
    readonly property int most: 20
    property var waiting: []

    function plain(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;");
    }

    function parseOptions(options: var, quietable: bool): var {
        const out = { appName: "", urgency: 1, expireTimeout: -1, isTransient: false, image: "", hints: quietable ? {} : { "x-muda": true } };
        const list = options ?? [];
        for (let i = 0; i < list.length; i++) {
            const flag = String(list[i]);
            if (flag === "-e" || flag === "--transient") {
                out.isTransient = true;
            } else if ((flag === "-u" || flag === "--urgency") && i + 1 < list.length) {
                const u = String(list[++i]).toLowerCase();
                out.urgency = u === "low" ? 0 : u === "critical" ? 2 : 1;
            } else if ((flag === "-t" || flag === "--expire-time") && i + 1 < list.length) {
                const t = Number(list[++i]);
                if (isFinite(t))
                    out.expireTimeout = t;
            } else if ((flag === "-a" || flag === "--app-name") && i + 1 < list.length) {
                out.appName = String(list[++i]);
            } else if ((flag === "-h" || flag === "--hint") && i + 1 < list.length) {
                const raw = String(list[++i]);
                const first = raw.indexOf(":"), second = first >= 0 ? raw.indexOf(":", first + 1) : -1;
                if (second < 0)
                    continue;
                const kind = raw.slice(0, first).toLowerCase(), key = raw.slice(first + 1, second), val = raw.slice(second + 1);
                const parsed = kind === "boolean" ? (val === "true" || val === "1") : (kind === "int" || kind === "byte" || kind === "double") ? Number(val) : val;
                out.hints[key] = parsed;
                if (key === "image-path" || key === "image_path")
                    out.image = String(val);
            }
        }
        return out;
    }

    function tell(title: string, text: string, icon: string, how = {}): void {
        const parsed = root.parseOptions(how.options, Boolean(how.quietable));
        root.waiting.slice(0, Math.max(0, root.waiting.length - root.most + 1)).forEach(n => n.release());
        const item = notice.createObject(root, {
            about: how.about ?? "",
            pressed: how.pressed ?? null,
            gone: how.over ?? null,
            summary: title,
            body: root.plain(text),
            appName: parsed.appName || how.app || root.app,
            appIcon: icon,
            image: parsed.image,
            hints: parsed.hints,
            expireTimeout: parsed.expireTimeout,
            urgency: parsed.urgency,
            isTransient: parsed.isTransient
        });
        item.actions = (how.buttons ?? []).map(([key, words]) => actionItem.createObject(item, {
            owner: item,
            identifier: String(key),
            text: String(words)
        }));
        root.waiting = [...root.waiting, item];
        Notifs.receive(item);
    }

    function lies(about: string): bool {
        return root.waiting.some(n => n.about === about);
    }

    function takeBack(about: string): void {
        root.waiting.filter(n => n.about === about).forEach(n => n.dismiss());
    }

    Component {
        id: actionItem

        QtObject {
            required property var owner
            required property string identifier
            required property string text

            function invoke(): void {
                owner?.choose(identifier);
            }
        }
    }

    Component {
        id: notice

        QtObject {
            id: entry

            property string about: ""
            property var pressed: null
            property var gone: null
            property bool tracked: false
            property string summary: ""
            property string body: ""
            property string appName: ""
            property string appIcon: ""
            property string image: ""
            property var hints: ({})
            property real expireTimeout: -1
            property int urgency: 1
            property bool resident: false
            property bool hasActionIcons: false
            property bool isTransient: false
            property list<var> actions: []
            property bool ended: false

            signal closed

            function choose(key: string): void {
                if (entry.ended)
                    return;
                const fn = entry.pressed;
                entry.pressed = null;
                fn?.(key);
            }

            function release(): void {
                entry.pressed = null;
                entry.gone = null;
                root.waiting = root.waiting.filter(n => n !== entry);
            }

            function dismiss(): void {
                if (entry.ended)
                    return;
                entry.ended = true;
                root.waiting = root.waiting.filter(n => n !== entry);
                const over = entry.gone;
                entry.pressed = null;
                entry.gone = null;
                entry.closed();
                over?.();
                Qt.callLater(() => entry.destroy());
            }
        }
    }
}
