// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    id: pack

    readonly property bool locks: kind.value !== "tar.zst"
    readonly property bool sure: key.text === "" || key.text === again.text
    readonly property bool fits: kind.value !== "zip" || /^[ -~]*$/.test(key.text) // 7-Zip locks a ZIP with nothing else

    title: Desk.tr("Pack")
    size: Qt.size(600, 440)

    Group {
        name: Desk.tr("Name")

        Entry {
            id: name

            Layout.fillWidth: true
            text: Desk.several ? Desk.files[0].split("/").slice(-2)[0] : Desk.first.replace(/(.)\.[^.]+$/, "$1")
        }
    }

    Group {
        name: Desk.tr("Format")

        Choice {
            id: kind

            Layout.fillWidth: true
            options: [[Desk.tr("ZIP, opens everywhere"), "zip"], [Desk.tr("7z, smallest"), "7z"], [Desk.tr("tar.zst, fastest"), "tar.zst"]]
        }
    }

    Group {
        visible: pack.locks
        name: Desk.tr("Password, if you want one")

        RowLayout {
            spacing: 10

            Entry {
                id: key

                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                secret: true
                hint: Desk.tr("Password")
            }

            Entry {
                id: again

                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                enabled: key.text !== ""
                secret: true
                hint: Desk.tr("Once more")
            }
        }
    }

    Item {
        Layout.fillHeight: true
    }

    Foot {
        note: !pack.fits ? Desk.tr("A ZIP takes no ñ, ü or é in its password, 7z does") : !pack.sure && again.text !== "" ? Desk.tr("The passwords are not the same") : key.text !== "" && kind.value === "zip" ? Desk.tr("The names in a ZIP can still be seen") : ""
        go: Desk.tr("Pack")
        ready: name.text.trim() !== "" && (!pack.locks || pack.sure && pack.fits)
        onDone: Desk.work("pack", { name: name.text.trim(), format: kind.value, password: pack.locks ? key.text : "" })
    }
}
