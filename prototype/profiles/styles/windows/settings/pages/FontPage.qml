// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// One font: a text of your own in it, what it says about itself, uninstall
Page {
    id: root

    readonly property var fonts: root.services?.fonts ?? null
    readonly property var faces: root.fonts?.details?.faces ?? []
    property int chosen: 0
    readonly property var face: root.faces[root.chosen] ?? null
    property int size: 32

    Label {
        page: root
        width: root.width
        text: root.fonts?.opened ?? ""
        font.pixelSize: 20
        font.weight: Font.DemiBold
        bottomPadding: 12
    }
    Card {
        page: root

        Column {
            width: parent.width
            spacing: 16

            TextBox {
                id: own

                page: root
                width: Math.min(420, parent.width)
                hint: root.tr("Type here to preview")
            }
            FontSample {
                width: parent.width
                page: root
                family: root.fonts?.opened ?? ""
                file: root.face?.file ?? ""
                font.styleName: root.face?.style ?? ""
                font.pixelSize: root.size
                maximumLineCount: 4
                text: own.text || root.tr("The quick brown fox jumps over the lazy dog")
            }
        }
    }
    Rectangle {
        width: root.width
        height: sizes.implicitHeight
        radius: root.kit?.cardRadius ?? 4
        color: root.kit?.cardColor ?? "#2b2b2b"
        border.width: 1
        border.color: root.kit?.cardBorderColor ?? "#353535"

        SliderRow {
            id: sizes

            anchors.fill: parent
            kit: root.kit
            control: QtObject {
                readonly property bool enabled: true
                readonly property string icon: "text_size"
                readonly property string label: root.tr("Change font size")
                readonly property real value: (root.size - 8) / 88
                readonly property string valueLabel: String(root.size)

                function moved(v: real): void {
                    root.size = Math.round(8 + v * 88);
                }
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Metadata")
    }
    PickRow {
        page: root
        icon: "rename"
        title: root.tr("Font face")
        choices: root.faces.map((f, i) => ({ text: f.style, value: i }))
        value: root.chosen
        otherText: root.fonts?.details ? "" : root.tr("One moment...")
        onPicked: v => root.chosen = v
    }
    Card {
        page: root
        visible: root.face !== null

        Column {
            width: parent.width
            spacing: 10

            Repeater {
                model: [
                    [root.tr("Full name"), root.face?.full],
                    [root.tr("Font file"), root.face?.file],
                    [root.tr("Version"), root.face?.version],
                    [root.tr("Manufacturer"), root.face?.maker],
                    [root.tr("Designer"), root.face?.designer],
                    [root.tr("Copyright"), root.face?.copyright],
                    [root.tr("License description"), root.face?.license]
                ].filter(l => l[1])

                Item {
                    id: line

                    required property var modelData

                    width: parent.width
                    height: what.height

                    Label {
                        page: root
                        width: 170
                        text: line.modelData[0]
                    }
                    Label {
                        id: what

                        page: root
                        x: 180
                        width: parent.width - x
                        soft: true
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                        text: line.modelData[1]
                    }
                }
            }
        }
    }
    ButtonRow {
        page: root
        icon: "delete"
        title: root.tr("Uninstall")
        sub: root.faces.some(f => f.own) ? root.tr("Its files go to the Recycle Bin") : root.tr("This font belongs to the system.")
        button: root.tr("Uninstall")
        ready: root.faces.some(f => f.own) && !root.fonts?.busy
        onPressed: gone.open()
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.fonts?.error ?? ""
    }

    Dialog {
        id: gone

        page: root
        title: root.tr("Uninstall %1?").arg(root.fonts?.opened ?? "")
        accept: root.tr("Uninstall")
        onAccepted: root.fonts.remove(root.fonts.opened, ok => {
            if (ok)
                root.nState.goBack();
        })

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("Programs that use this font show another one instead.")
        }
    }
}
