// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, its frame around two of its pages
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "file:///usr/local/lib/muda/first-account/ui"

ShellRoot {
    id: root

    property string state
    property var question: null
    property bool makeNext: false
    readonly property var untilThen: ({
            en: "Until you choose a password, the disk of this PC opens with the word:  fun",
            es: "Hasta que elijas una contraseña, el disco de este PC se abre con la palabra:  fun",
            pt: "Até escolher uma palavra-passe, o disco deste PC abre com a palavra:  fun",
            de: "Bis du ein Passwort wählst, öffnet sich die Platte dieses PCs mit dem Wort:  fun"
        })

    function ask(question: var): void {
        root.state = "asking";
        root.question = question;
        door.connected = true;
    }
    function make(): void {
        root.ask({ name: person.name, password: person.password, language: person.language, keyboard: person.keyboard, zone: person.timezone, recovery: person.recovery });
    }
    function answered(told: var): void {
        const key = root.question?.ask === "key";
        root.question = null;
        root.state = told.ok !== true ? "failed" : key ? "" : "made";
        if (root.state !== "")
            return;
        person.confirmed = "";
        person.recovery = told.recovery;
        if (person.at === "language")
            return;
        if (person.recovery)
            person.at = "key";
        else
            root.makeNext = true;
    }

    Socket {
        id: door

        path: "/run/muda-first-account.sock"
        onConnectedChanged: {
            if (connected) {
                write(JSON.stringify(root.question) + "\n");
                flush();
            } else if (root.makeNext) {
                root.makeNext = false;
                Qt.callLater(root.make);
            } else if (root.state === "asking")
                root.state = "failed";
        }
        onError: if (root.state === "asking") root.state = "failed"
        parser: SplitParser {
            onRead: line => {
                let told = {};
                try {
                    told = JSON.parse(line);
                } catch (e) {}
                root.answered(told);
                door.connected = false;
            }
        }
    }

    PanelWindow {
        id: window

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "black"

        Answers {
            id: person

            readonly property bool busy: root.state === "asking" || root.state === "made"
            readonly property bool mayGoBack: (person.at !== "language" || person.choosing !== "") && !person.busy

            function type(): void {
                const [layout, variant] = person.keyboard.split(":");
                Quickshell.execDetached(["hyprctl", "eval", `hl.config({ input = { kb_layout = "${layout}", kb_variant = "${variant ?? ""}" } })`]);
            }
            function next(): void {
                if (person.busy)
                    return;
                if (person.choosing)
                    person.choosing = "";
                else if (person.at === "language")
                    person.at = "you";
                else if (person.wrong)
                    person.move(true);
                else if (person.at === "you")
                    root.ask({ ask: "key" });
                else
                    root.make();
            }
            function before(): void {
                if (person.busy)
                    return;
                if (person.choosing)
                    person.choosing = "";
                else
                    person.at = person.at === "key" ? "you" : "language";
            }
            function move(on: bool): void {
                (window.contentItem.Window.activeFocusItem ?? person).nextItemInFocusChain(on)?.forceActiveFocus();
            }
            function tellTheUnit(): void {
                Quickshell.execDetached(["systemd-notify", "--ready"]);
            }
            function begin(): void {
                person.forceActiveFocus();
                person.move(true);
            }

            anchors.fill: parent
            focus: true
            at: "language"
            onAtChanged: Qt.callLater(person.begin)
            onChoosingChanged: Qt.callLater(person.begin)
            onNameChanged: root.state = ""
            onPasswordChanged: root.state = ""
            onKeyboardChanged: person.type()
            Component.onCompleted: {
                const lang = (Quickshell.env("LANG") ?? "").slice(0, 2);
                T.lang = ["es", "pt", "de"].includes(lang) ? lang : "en";
                T.keys = true;
                person.type();
                Qt.callLater(person.begin);
                Qt.callLater(person.tellTheUnit);
                root.ask({ ask: "key" });
            }
            Keys.onReturnPressed: e => e.isAutoRepeat || person.next()
            Keys.onEnterPressed: e => e.isAutoRepeat || person.next()
            Keys.onEscapePressed: person.before()
            Keys.onUpPressed: person.move(false)
            Keys.onDownPressed: person.move(true)

            WayBack {
                can: person.mayGoBack
                onBack: person.before()
            }

            Image {
                anchors.fill: parent
                source: "file:///usr/local/lib/muda/first-account/ui/room.jpg"
                fillMode: Image.PreserveAspectCrop
            }
            Rectangle {
                anchors.centerIn: parent
                width: 872
                height: 720
                scale: Math.min(1, (person.width - 32) / width, (person.height - 32) / height)
                radius: 40
                color: "#1c1c1d"
                border.color: "#22ffffff"

                Column {
                    id: head

                    x: 64
                    y: 64
                    width: parent.width - 128
                    spacing: 8

                    Words {
                        text: T.tr(person.step.title)
                        font.pixelSize: 34
                        font.weight: 600
                        font.letterSpacing: -.6
                    }
                    Words {
                        width: parent.width
                        text: T.tr(person.step.sub)
                        color: "#a5a5aa"
                        font.pixelSize: 16
                    }
                }
                Loader {
                    x: 64
                    anchors.top: head.bottom
                    anchors.topMargin: 30
                    width: head.width
                    enabled: !person.busy
                    sourceComponent: ({ language: language, you: you, key: key })[person.at]
                }
                Words {
                    x: 64
                    width: head.width
                    anchors.bottom: go.top
                    anchors.bottomMargin: 24
                    visible: person.at === "language" && !person.choosing && person.recovery !== ""
                    text: root.untilThen[T.lang] ?? root.untilThen.en
                    font.pixelSize: 20
                    font.weight: Font.Medium
                }
                Link {
                    x: 64
                    anchors.verticalCenter: go.verticalCenter
                    visible: person.mayGoBack
                    text: T.tr("Back")
                    font.pixelSize: 16
                    onClicked: person.before()
                }
                Words {
                    anchors.right: go.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: go.verticalCenter
                    visible: root.state !== ""
                    text: T.tr(({ asking: "One moment", made: "Muda is ready", failed: "It did not work" })[root.state] ?? "")
                    color: "#c4c4c8"
                    font.pixelSize: 14
                }
                Rectangle {
                    id: go

                    anchors.right: parent.right
                    anchors.rightMargin: 64
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 48
                    width: Math.max(132, says.implicitWidth + 48)
                    height: 46
                    radius: 10
                    color: "#e4e4e7"
                    opacity: person.wrong || person.busy ? .35 : 1
                    activeFocusOnTab: !person.wrong && !person.busy
                    Keys.onSpacePressed: person.next()

                    Words {
                        id: says

                        anchors.centerIn: parent
                        text: T.tr(root.state === "failed" ? "Try again" : "Next")
                        color: "#141415"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    Ring {
                        border.color: "#141415"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !person.wrong && !person.busy
                        onClicked: person.next()
                    }
                }
            }
        }
    }

    Component {
        id: language

        LanguagePage { app: person }
    }
    Component {
        id: you

        YouPage { app: person }
    }
    Component {
        id: key

        KeyPage { app: person }
    }
}
