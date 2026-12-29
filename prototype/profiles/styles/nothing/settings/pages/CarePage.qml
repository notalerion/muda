// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The backup, something is wrong, files back: one page, the parts take each other's place
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null
    readonly property var care: root.services?.care ?? null
    // "", "repair", "place", "copies", "versions"
    property string view: ""
    property var held: null
    readonly property bool set: Boolean(root.care?.target)

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    onCareChanged: {
        if (root.care && !root.held) {
            root.held = root.care;
            root.held.hold(true);
            // `muda care versions PATH`
            if (root.held.takeWanted())
                root.view = "versions";
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Pill {
        x: 18
        visible: root.view !== ""
        kit: root.kit
        text: root.tr("Back")
        onClicked: root.view = root.view === "versions" && root.care.shown ? "copies" : ""
    }

    Loader {
        id: part

        width: parent.width
        active: root.view !== ""
        visible: active
        source: ({ repair: "CareRepair.qml", place: "CarePlace.qml", copies: "CareCopies.qml", versions: "CareVersions.qml" })[root.view] ?? ""
        onLoaded: {
            item.width = Qt.binding(() => part.width);
            item.kit = Qt.binding(() => root.kit);
            item.services = Qt.binding(() => root.services);
            item.opened.connect(view => root.view = view);
        }
    }

    Column {
        width: parent.width
        visible: root.view === ""
        spacing: 18

        Column {
            width: parent.width
            spacing: 8

            Text {
                x: 18
                text: root.care?.running ? `${Math.floor((root.care.progress.part ?? 0) * 100)} %` : !root.set ? root.tr("No backup") : (root.care?.days ?? -1) < 0 ? root.tr("Never") : root.care.days === 0 ? root.tr("Today") : root.care.days === 1 ? root.tr("1 day ago") : root.tr("%1 days ago").arg(root.care.days)
                color: root.kit?.fg ?? "#f2f2f2"
                font {
                    family: root.kit?.dotFont ?? "Doto"
                    pixelSize: 48
                    weight: Font.Black
                    variableAxes: ({ "ROND": 100, "wght": 900 })
                }
            }
            Dots {
                x: 18
                width: parent.width - 36
                visible: Boolean(root.care?.running)
                kit: root.kit
                // Never red: full is good here
                level: Math.min(0.9, root.care?.progress.part ?? 0)
            }
            Words {
                kit: root.kit
                bad: root.care?.level === "bad"
                text: root.care?.available === false ? root.tr("The module care is not here.") : root.care?.sentence ?? ""
            }
            Words {
                kit: root.kit
                bad: true
                text: root.care?.error ?? ""
            }
        }

        Group {
            kit: root.kit
            title: root.tr("Backup")

            Line {
                kit: root.kit
                icon: "history"
                title: root.set ? root.care.where : root.tr("Set up a backup")
                sub: root.set ? root.care.lastText : root.tr("To another disk, a folder in the network or a server")
                actions: !root.set ? [{ text: root.tr("Set up"), off: !root.care?.backup.tool, run: () => root.view = "place" }] : [
                    { text: root.care.running ? root.tr("Stop") : root.tr("Back up now"), run: () => root.care.running ? root.care.stop() : root.care.start() }
                ]
            }
            Line {
                visible: root.set
                kit: root.kit
                icon: "folder"
                title: root.tr("Get files back")
                sub: root.tr("Look into the copies, also for what was deleted")
                actions: [{ text: root.tr("Look"), run: () => {
                            root.care.shown = null;
                            root.view = "copies";
                        } }]
            }
            Line {
                visible: root.set
                kit: root.kit
                icon: "check"
                title: root.tr("Can it be read back?")
                sub: root.care?.testText ?? ""
                actions: [{ text: root.tr("Try"), off: Boolean(root.care?.searching) || Boolean(root.care?.running), run: () => root.care.test() }]
            }
        }

        Group {
            kit: root.kit
            title: root.tr("Something is wrong")

            Repeater {
                model: root.care?.areas ?? []

                Line {
                    id: area

                    required property var modelData

                    kit: root.kit
                    icon: area.modelData.icon
                    title: area.modelData.title
                    sub: area.modelData.sub
                    clickable: true
                    actions: [{ text: root.tr("Look"), run: () => area.clicked() }]
                    onClicked: {
                        root.care.look(area.modelData.id);
                        root.view = "repair";
                    }
                }
            }
        }

        Group {
            visible: root.set
            kit: root.kit
            title: root.tr("Plan")

            Toggle {
                kit: root.kit
                title: root.tr("Back up by itself")
                sub: root.tr("A missed time is made up for. On battery it waits")
                on: Boolean(root.care?.plan.on)
                onMoved: v => root.care.setPlan("on", v)
            }
            Choice {
                kit: root.kit
                title: root.tr("How often")
                choices: root.care?.times ?? []
                value: root.care?.plan.every ?? null
                onPicked: v => root.care.setPlan("every", v)
            }
            Choice {
                kit: root.kit
                title: root.tr("Keep copies for")
                sub: root.tr("The older, the fewer")
                choices: root.care?.keeps ?? []
                value: root.care?.plan.keep ?? null
                onPicked: v => root.care.setPlan("keep", v)
            }
        }

        Group {
            visible: root.set
            kit: root.kit
            title: root.tr("What is copied")

            Toggle {
                kit: root.kit
                title: root.tr("Everything in your home folder")
                sub: root.tr("With the settings of programs. Without the bin and temporary files")
                on: Boolean(root.care?.wholeHome)
                onMoved: v => root.care.setWhole(v)
            }
            Repeater {
                model: root.care?.folders ?? []

                Toggle {
                    required property var modelData

                    kit: root.kit
                    title: modelData.title
                    sub: modelData.title === modelData.path ? "" : modelData.path
                    on: modelData.on
                    onMoved: v => root.care.setFolder(modelData.path, v)
                }
            }
            Entry {
                kit: root.kit
                title: root.tr("Another folder, then Enter")
                hint: "/srv/photos"
                onAccepted: {
                    root.care.setFolder(text, true);
                    text = "";
                }
            }
        }

        Group {
            visible: root.set
            kit: root.kit
            title: root.tr("What is left out")

            Repeater {
                model: root.care?.skips ?? []

                Toggle {
                    required property var modelData

                    kit: root.kit
                    title: modelData.title
                    sub: modelData.sub
                    on: modelData.on
                    onMoved: v => root.care.setSkip(modelData.key, v)
                }
            }
            Repeater {
                model: root.care?.plan.patterns ?? []

                Line {
                    id: pattern

                    required property string modelData

                    kit: root.kit
                    title: pattern.modelData
                    actions: [{ text: root.tr("Remove"), run: () => root.care.removePattern(pattern.modelData) }]
                }
            }
            Entry {
                kit: root.kit
                title: root.tr("Other names, then Enter")
                hint: "*.tmp"
                onAccepted: {
                    root.care.addPattern(text);
                    text = "";
                }
            }
        }

        Group {
            visible: root.set
            kit: root.kit
            title: root.tr("Place")

            Line {
                id: place

                property bool sure: false

                kit: root.kit
                icon: "hard_drive"
                title: place.sure ? root.tr("Forget this place and its password here?") : root.care?.where ?? ""
                sub: root.tr("The copies are not deleted")
                actions: place.sure ? [{ text: root.tr("Cancel"), run: () => place.sure = false }, {
                        text: root.tr("Forget"),
                        bad: true,
                        run: () => {
                            place.sure = false;
                            root.care.forget();
                        }
                    }] : [{ text: root.tr("Change"), run: () => root.view = "place" }, { text: root.tr("Forget"), off: Boolean(root.care?.running), run: () => place.sure = true }]
            }
        }
    }
}
