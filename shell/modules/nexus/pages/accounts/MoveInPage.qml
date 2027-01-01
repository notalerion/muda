// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at care/BackupPage.qml and AddUserPage.qml, whose rows and form these are; the way through is that of the first start of Windows
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var service: SettingsKit.services?.moveIn ?? null
    readonly property string phase: root.service?.phase ?? ""
    readonly property bool resting: root.phase === "choose" || root.phase === "done"
    readonly property bool passwordsDiffer: withWifi.checked && sameAgain.text !== "" && sameAgain.text !== filePassword.text
    readonly property bool canSave: !withWifi.checked || filePassword.text !== "" && sameAgain.text === filePassword.text

    function emptyPasswords(): void {
        word.clear();
        filePassword.clear();
        sameAgain.clear();
    }

    function unlock(): void {
        if (word.text === "")
            return;
        root.service.open(word.text);
        word.clear();
    }

    title: Tr.tr("Bring your things")
    isSubPage: true
    onPhaseChanged: root.emptyPasswords()
    Component.onCompleted: root.service?.enter()
    Component.onDestruction: root.service?.leave()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.service?.sentence ?? ""
        }

        NoteText {
            bad: true
            text: root.service?.trouble ?? ""
        }

        Group {
            visible: root.phase === "choose"
            first: true

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.service?.diskRows ?? []
                }

                NavRow {
                    id: disk

                    required property var modelData

                    icon: "folder_copy"
                    text: disk.modelData.title
                    subtext: disk.modelData.sub
                    disabled: disk.modelData.off
                    onClicked: root.service.chooseDisk(disk.modelData.disk)
                }
            }

            NavRow {
                icon: "folder"
                text: Tr.tr("Choose a folder or a file")
                subtext: Tr.tr("A file of Muda is made on the other computer, on this same page")
                onClicked: root.service.chooseFolder()
            }
        }

        Group {
            visible: root.phase === "password"
            first: true

            TextFieldRow {
                id: word

                secret: true
                label: Tr.tr("Password")
                onAccepted: root.unlock()
            }

            RowButton {
                icon: "lock_open"
                text: Tr.trCtx("Open", "button")
                disabled: word.text === ""
                onClicked: root.unlock()
            }
        }

        Group {
            visible: root.phase === "homes"
            first: true

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.service?.personRows ?? []
                }

                NavRow {
                    id: person

                    required property var modelData

                    icon: "person"
                    text: person.modelData.title
                    subtext: person.modelData.sub
                    disabled: person.modelData.off
                    onClicked: root.service.choosePerson(person.modelData.id)
                }
            }
        }

        Group {
            visible: root.phase === "list" && root.service.kindRows.length > 0
            first: true

            ToggleRow {
                text: Tr.tr("Mark all")
                checked: Boolean(root.service?.allMarked)
                onToggled: root.service.markAll(checked)
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.service?.kindRows ?? []
                }

                ToggleRow {
                    id: kind

                    required property var modelData

                    text: kind.modelData.title
                    subtext: kind.modelData.sub
                    disabled: kind.modelData.off
                    checked: kind.modelData.marked
                    onToggled: root.service.mark(kind.modelData.id, checked)
                }
            }
        }

        Repeater {
            model: KeyedRows {
                objectProp: "id"
                rows: root.phase === "list" ? root.service.kindRows.filter(k => k.full !== "") : []
            }

            NoteText {
                required property var modelData

                text: Tr.tr("The widget runs this command: %1").arg(modelData.full)
            }
        }

        Group {
            visible: root.phase === "save"
            enabled: !root.service?.picking
            first: true

            ToggleRow {
                id: withWifi

                text: Tr.tr("Saved Wi-Fi")
                subtext: Tr.tr("With its passwords, so the file gets one too")
                onToggled: root.emptyPasswords()
            }

            TextFieldRow {
                id: filePassword

                visible: withWifi.checked
                secret: true
                label: Tr.tr("Password for the file")
            }

            TextFieldRow {
                id: sameAgain

                visible: withWifi.checked
                secret: true
                label: Tr.tr("The same password again")
            }

            RowButton {
                icon: "upload"
                text: Tr.tr("Choose where to save it")
                disabled: !root.canSave
                onClicked: root.service.save(withWifi.checked ? filePassword.text : "")
            }
        }

        NoteText {
            bad: root.passwordsDiffer
            text: root.phase !== "save" || !withWifi.checked ? "" : root.passwordsDiffer ? Tr.tr("The passwords are not the same") : Tr.tr("Without this password nobody can open the file, not even you. Networks of a company and VPN stay out.")
        }

        NoteText {
            bad: root.service?.fits === false
            text: root.service?.roomText ?? ""
        }

        LevelRow {
            visible: Boolean(root.service?.canStop)
            label: root.service?.progressText ?? ""
            subtext: root.service?.now ?? ""
            headline: `${Math.floor(level * 100)} %`
            detail: label
            level: root.service?.done ?? 0
            bad: false
        }

        Group {
            visible: !root.resting && (!root.service?.busy || root.service.canStop)

            RowButton {
                visible: root.phase === "list" && root.service.kindRows.length > 0
                icon: "download"
                text: Tr.tr("Bring them")
                disabled: !root.service?.ready
                onClicked: root.service.bring()
            }

            RowButton {
                visible: Boolean(root.service?.canStop)
                icon: "close"
                text: Tr.tr("Stop")
                onClicked: root.service.stop()
            }

            RowButton {
                visible: !root.service?.busy
                icon: "arrow_back"
                text: ["save", "saved"].includes(root.phase) ? Tr.tr("Back") : Tr.tr("Choose something else")
                onClicked: root.service.back()
            }
        }

        Group {
            visible: root.phase === "choose"

            NavRow {
                icon: "upload"
                text: Tr.tr("Save the things of this computer")
                subtext: Tr.tr("In a file, for another computer with Muda")
                onClicked: root.service.startSaving()
            }
        }

        SectionHeader {
            visible: root.phase === "choose" && root.service.lastRows.length > 0
            text: Tr.tr("What came last time")
        }

        NoteText {
            text: root.phase === "choose" && root.service.lastRows.length > 0 ? root.service.lastSentence : ""
        }

        Repeater {
            model: KeyedRows {
                objectProp: "id"
                rows: root.resting ? root.service?.lastRows ?? [] : []
            }

            ColumnLayout {
                id: came

                required property var modelData

                Layout.fillWidth: true
                spacing: 0

                InfoRow {
                    first: true
                    last: true
                    label: came.modelData.title
                    subtext: came.modelData.sub
                }

                Repeater {
                    model: came.modelData.notes

                    NoteText {
                        required property string modelData

                        text: modelData
                    }
                }
            }
        }

        Group {
            visible: root.resting && (root.phase === "done" || Boolean(root.service?.canTakeBack))

            ConfirmRow {
                visible: Boolean(root.service?.canTakeBack)
                icon: "history"
                action: Tr.tr("Take it back")
                question: Tr.tr("Press again to take it back")
                subtext: sure ? Tr.tr("The setups that came are removed, with what you changed in them since") : Tr.tr("Setups, wallpaper, pins and shortcuts as before. Files and Wi-Fi stay")
                onConfirmed: root.service.takeBack()
            }

            RowButton {
                visible: root.phase === "done"
                icon: "download"
                text: Tr.tr("Bring something else")
                onClicked: root.service.back()
            }
        }

        SectionHeader {
            visible: root.resting && root.service.programRows.length > 0
            text: Tr.tr("Programs that were on the other computer")
        }

        Group {
            visible: root.resting && root.service.programRows.length > 0
            first: true

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.resting ? root.service?.programRows ?? [] : []
                }

                NavRow {
                    id: program

                    required property var modelData

                    icon: "apps"
                    text: program.modelData.title
                    subtext: program.modelData.sub
                    disabled: program.modelData.off
                    onClicked: root.service.openProgram(program.modelData.id)
                }
            }
        }
    }
}
