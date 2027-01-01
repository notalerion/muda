// SPDX-License-Identifier: GPL-3.0-or-later
// The whole part `ask` without a look: questions of programs outside, one after the other. A style gives its skin.
// New: looked at PasswordSurface.qml, which asks for one word only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Scope {
    id: root

    property ShellScreen screen: null
    property var tokens: null
    property var services: null
    property var bus: null
    property bool committed: false
    readonly property bool surfaceReady: true
    required property DesktopSkin skin

    readonly property var link: root.committed ? root.services?.asks?.current ?? null : null

    readonly property bool isFont: root.link?.asked.kind === "open" && root.link.asked.path !== "" && root.link.asked.type.startsWith("font/")

    function screenOf(link: var): ShellScreen {
        return Quickshell.screens.find(s => s.name === link.screenName) ?? Quickshell.screens[0] ?? null;
    }

    Variants {
        model: root.link?.asked.kind === "open" && !root.isFont ? [root.link] : []

        AppChooser {
            id: chooser

            required property var modelData
            readonly property var asked: chooser.modelData.asked

            screen: root.screenOf(chooser.modelData)
            services: root.services
            skin: root.skin
            suggested: chooser.modelData.suggested
            others: chooser.modelData.others
            ready: chooser.modelData.listed && (chooser.asked.file !== "" || chooser.scheme !== "")
            scheme: chooser.asked.file === "" ? chooser.asked.scheme : ""
            link: chooser.asked.link
            type: chooser.asked.type
            take: app => {
                if (!root.services.asks.takes(chooser.modelData))
                    return;
                root.services.offers.take(app.key, chooser.asked.path, chooser.asked.link);
                root.services.asks.refuse(chooser.modelData);
            }
            inBrowser: mail => {
                if (!root.services.asks.takes(chooser.modelData))
                    return;
                root.services.offers.chooseMail(mail.id, chooser.link);
                root.services.asks.refuse(chooser.modelData);
            }
            chosenId: chooser.asked.last
            ending: chooser.endingOf(chooser.asked.file)
            title: chooser.scheme !== "" ? chooser.linkTitle : chooser.fileTitle
            note: chooser.link !== "" ? chooser.address : chooser.asked.path !== "" ? chooser.asked.file : chooser.tr("Asked by %1").arg(chooser.asked.program.name || chooser.tr("a program on this computer"))
                + (chooser.asked.file !== "" ? `: ${chooser.asked.file}` : "")
            open: (app, always) => root.services.asks.open(chooser.modelData, app, always)
            closesBeside: root.services.asks.listening
            onDismissed: root.services.asks.refuse(chooser.modelData)
            onBackingWindowVisibleChanged: {
                if (chooser.backingWindowVisible)
                    root.services.asks.shown();
            }
        }
    }

    Variants {
        model: root.isFont ? [root.link] : []

        FontLook {
            id: look

            required property var modelData

            screen: root.screenOf(look.modelData)
            services: root.services
            skin: root.skin
            path: look.modelData.asked.path
            listening: root.services.asks.takes(look.modelData)
            onDone: root.services.asks.refuse(look.modelData)
            onBackingWindowVisibleChanged: {
                if (look.backingWindowVisible)
                    root.services.asks.shown();
            }
        }
    }

    Variants {
        model: root.link?.asked.kind === "allow" ? [root.link] : []

        AllowQuestion {
            id: question

            required property var modelData

            screen: root.screenOf(question.modelData)
            services: root.services
            skin: root.skin
            asked: question.modelData.asked
            closesBeside: root.services.asks.listening
            onDismissed: root.services.asks.refuse(question.modelData)
            onAnswered: yes => root.services.asks.allow(question.modelData, yes)
            onBackingWindowVisibleChanged: {
                if (question.backingWindowVisible)
                    root.services.asks.shown();
            }
        }
    }
}
