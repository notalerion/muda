// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    id: media

    property var facts: []
    readonly property bool film: media.facts.length === 0 || media.facts.some(f => f.film)
    readonly property bool picture: ["mp4", "webm", "mkv"].includes(format.value)
    readonly property real start: media.seconds(from.text)
    readonly property real stop: media.seconds(to.text)
    readonly property bool cuts: media.start > 0 || media.stop > 0
    readonly property bool timesOk: media.start >= 0 && media.stop >= 0 && (media.stop === 0 || media.stop > media.start)

    // 1:02:03, 2:03 or 45.5; -1 when it is none of them
    function seconds(text: string): real {
        const time = text.trim();
        if (time === "")
            return 0;
        return /^\d+(:\d{1,2}){0,2}(\.\d+)?$/.test(time) ? time.split(":").reduce((sum, part) => sum * 60 + Number(part), 0) : -1;
    }

    title: Desk.tr("Films and sound")
    size: Qt.size(600, 600)
    Component.onCompleted: Desk.ask("facts", {}, a => media.facts = a.items ?? [])

    Group {
        name: Desk.tr("Format")

        Choice {
            id: format

            Layout.fillWidth: true
            options: [[Desk.tr("Same"), ""], ...(media.film ? [["MP4", "mp4"], ["WebM", "webm"], ["MKV", "mkv"]] : []),
                ["MP3", "mp3"], ["M4A", "m4a"], ["Opus", "opus"], ["FLAC", "flac"], ...(media.film ? [] : [["WAV", "wav"]])]
        }
    }

    Group {
        visible: media.picture
        name: Desk.tr("Size of the file")

        Choice {
            id: small

            Layout.fillWidth: true
            options: [[Desk.tr("Like the original"), 0], [Desk.tr("Smaller"), 1], [Desk.tr("Smallest"), 2]]
        }
    }

    Group {
        visible: media.picture
        name: Desk.tr("Height of the picture")

        Choice {
            id: tall

            Layout.fillWidth: true
            options: [[Desk.tr("As it is"), 0], ["1080", 1080], ["720", 720], ["480", 480]]
        }
    }

    Group {
        name: Desk.tr("Only a part")

        RowLayout {
            spacing: 10

            Entry {
                id: from

                implicitWidth: 130
                hint: Desk.tr("From 0:00")
            }

            Entry {
                id: to

                implicitWidth: 130
                hint: media.facts[0]?.seconds ? Desk.tr("To %1").arg(new Date(media.facts[0].seconds * 1000).toISOString().slice(11, 19)) : Desk.tr("To the end")
            }

            Tick {
                id: exact

                visible: format.value === "" && media.cuts && media.film
                text: Desk.tr("Exact to the picture, slower")
            }
        }
    }

    Item {
        Layout.fillHeight: true
    }

    Foot {
        note: !media.timesOk ? Desk.tr("Times are written like 1:30") : format.value === "" && !media.cuts ? Desk.tr("Choose a format or a part") : Desk.tr("The original files stay as they are")
        go: format.value === "" && media.cuts ? Desk.tr("Cut") : Desk.tr("Convert")
        ready: media.timesOk && (format.value !== "" || media.cuts)
        onDone: Desk.work("media", { format: format.value, small: small.value, height: tall.value, start: media.start, stop: media.stop, exact: exact.on })
    }
}
