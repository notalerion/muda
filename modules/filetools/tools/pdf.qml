// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    id: pdf

    property var pages: ({})

    function pagesText(file: string): string {
        const count = pdf.pages[file] ?? 0;
        return count === 0 ? Desk.tr("Pages") : count === 1 ? Desk.tr("1 page") : Desk.tr("%1 pages").arg(count);
    }

    title: Desk.tr("PDF")
    size: Qt.size(600, 520)
    spacing: 14
    Component.onCompleted: Desk.ask("facts", {}, a => {
        const pages = {};
        for (const item of a.items ?? [])
            pages[item.path] = item.pages;
        pdf.pages = pages;
    })

    Choice {
        id: way

        Layout.fillWidth: true
        options: [...(Desk.several ? [[Desk.tr("Join"), "join"]] : []), [Desk.tr("Split"), "split"], [Desk.tr("Make smaller"), "smaller"]]
    }

    Card {
        visible: way.value === "join"
        Layout.fillWidth: true
        Layout.fillHeight: true

        Rows {
            anchors.fill: parent
            anchors.margins: 8
            model: Desk.files

            delegate: Item {
                id: sheet

                required property string modelData
                required property int index

                function shift(by: int): void {
                    const files = [...Desk.files];
                    files.splice(sheet.index + by, 0, ...files.splice(sheet.index, 1));
                    Desk.files = files;
                }

                width: ListView.view.width
                height: 44

                Word {
                    x: 12
                    width: parent.width - 220
                    anchors.verticalCenter: parent.verticalCenter
                    text: `${sheet.index + 1}   ${Desk.nameOf(sheet.modelData)}`
                    elide: Text.ElideMiddle
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Word {
                        anchors.verticalCenter: parent.verticalCenter
                        soft: true
                        rightPadding: 8
                        text: pdf.pagesText(sheet.modelData)
                    }

                    Push {
                        implicitWidth: 34
                        implicitHeight: 30
                        usable: sheet.index > 0
                        text: "↑"
                        onClicked: sheet.shift(-1)
                    }

                    Push {
                        implicitWidth: 34
                        implicitHeight: 30
                        usable: sheet.index < Desk.files.length - 1
                        text: "↓"
                        onClicked: sheet.shift(1)
                    }
                }
            }
        }
    }

    Group {
        visible: way.value === "split"
        name: Desk.several ? Desk.tr("Pages") : pdf.pagesText(Desk.files[0])

        Choice {
            id: cut

            Layout.fillWidth: true
            options: [[Desk.tr("Every page by itself"), false], [Desk.tr("These pages"), true]]
        }

        Entry {
            id: ranges

            visible: cut.value
            Layout.fillWidth: true
            hint: Desk.tr("1-3, 5, 8-10: a file for each")
        }
    }

    Group {
        visible: way.value === "smaller"
        name: Desk.tr("Pictures in it")

        Choice {
            id: quality

            Layout.fillWidth: true
            chosen: 1
            options: [[Desk.tr("Small"), 40], [Desk.tr("Good"), 60], [Desk.tr("Best"), 80]]
        }

        Word {
            soft: true
            text: Desk.tr("Text stays sharp and can still be searched")
        }
    }

    Item {
        visible: way.value !== "join"
        Layout.fillHeight: true
    }

    Foot {
        note: Desk.tr("The original files stay as they are")
        go: way.options[way.chosen][0]
        ready: way.value !== "split" || !cut.value || ranges.text.trim() !== ""
        onDone: Desk.work("pdf", { way: way.value, ranges: cut.value ? ranges.text : "", quality: quality.value })
    }
}
