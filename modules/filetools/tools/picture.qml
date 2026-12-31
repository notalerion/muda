// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    title: Desk.tr("Change pictures")
    size: Qt.size(600, 560)

    Group {
        name: Desk.tr("Size")

        Choice {
            id: size

            Layout.fillWidth: true
            options: [[Desk.tr("As it is"), {}], [Desk.tr("Small 854"), { side: 854 }], [Desk.tr("Medium 1366"), { side: 1366 }], [Desk.tr("Large 1920"), { side: 1920 }],
                [Desk.tr("4K 3840"), { side: 3840 }], [Desk.tr("Half"), { percent: 50 }]]
        }
    }

    Group {
        name: Desk.tr("Format")

        Choice {
            id: format

            Layout.fillWidth: true
            options: [[Desk.tr("Same"), ""], ["JPEG", "jpg"], ["PNG", "png"], ["WebP", "webp"], ["AVIF", "avif"], ["HEIC", "heic"]]
        }
    }

    Group {
        name: Desk.tr("Turn")

        Choice {
            id: turn

            Layout.fillWidth: true
            options: [[Desk.tr("No"), 0], [Desk.tr("Right"), 90], [Desk.tr("Upside down"), 180], [Desk.tr("Left"), 270]]
        }
    }

    Group {
        name: Desk.tr("Quality")

        Choice {
            id: quality

            Layout.fillWidth: true
            chosen: 1
            options: [[Desk.tr("Small file"), 60], [Desk.tr("Good"), 80], [Desk.tr("Best"), 94]]
        }
    }

    Tick {
        id: clean

        text: Desk.tr("Remove place, camera and date")
    }

    Item {
        Layout.fillHeight: true
    }

    Foot {
        note: Desk.tr("The original files stay as they are")
        go: Desk.tr("Save copies")
        onDone: Desk.work("pictures", { format: format.value, turn: turn.value, quality: quality.value, clean: clean.on, size: size.value })
    }
}
