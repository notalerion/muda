// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look

Item {
    id: page

    required property FirstStart start
    readonly property var service: page.start.service
    // "Next" installs what is ticked and goes on while it runs
    readonly property bool installs: page.start.online && !page.service.installing && page.service.chosen.length > 0
    readonly property string nextText: page.installs ? Tr.tr("Install %1 and go on").arg(page.service.chosen.length) : Tr.tr("Next")

    function leave(): void {
        if (page.installs)
            page.service.install();
    }

    Flickable {
        anchors.fill: parent
        anchors.bottomMargin: action.height + 12
        contentHeight: groups.height
        clip: true

        Column {
            id: groups

            width: parent.width
            spacing: 6

            Repeater {
                model: page.service.groups

                Column {
                    id: group

                    required property var modelData

                    width: parent.width
                    spacing: 6

                    LookText {
                        topPadding: 8
                        text: Tr.tr(group.modelData.name)
                        font.weight: Font.DemiBold
                    }
                    Grid {
                        width: parent.width
                        columns: 2
                        spacing: 6

                        Repeater {
                            model: group.modelData.programs

                            LookRow {
                                required property var modelData

                                width: (parent.width - 6) / 2
                                box: true
                                enabled: !modelData.installed && !modelData.coming && !page.service.installing
                                opacity: enabled ? 1 : 0.55
                                chosen: modelData.installed || modelData.coming || page.service.chosen.includes(modelData.package)
                                title: modelData.name
                                sub: modelData.installed ? Tr.tr("Installed") : modelData.coming ? Tr.tr("Chosen during the installation, comes by itself") : Tr.tr(modelData.about)
                                onClicked: page.service.choose(modelData.package, !chosen)
                            }
                        }
                    }
                }
            }
        }
    }
    LookText {
        id: action

        anchors.bottom: parent.bottom
        width: parent.width
        soft: true
        font.pixelSize: 12
        maximumLineCount: 2
        elide: Text.ElideRight
        color: page.service.error ? Look.bad : Look.subfg
        text: page.service.programsText || (page.start.online ? Tr.tr("The whole system is brought up to date with them. You can go on meanwhile.") : Tr.tr("There is no internet, so nothing is installed now. You can add programs later."))
    }
}
