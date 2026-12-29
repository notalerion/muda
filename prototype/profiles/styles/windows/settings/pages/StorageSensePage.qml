// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Settings > System > Storage > Storage Sense
Page {
    id: root

    readonly property var care: root.services?.care ?? null

    onCareChanged: root.care?.loadClean()
    Component.onCompleted: root.care?.loadClean()

    SwitchRow {
        page: root
        icon: "broom"
        title: root.tr("Automatic cleanup of files")
        sub: root.care?.cleanText ?? ""
        on: Boolean(root.care?.rules.on)
        onMoved: on => root.care.setRule("on", on)
    }
    Heading {
        page: root
        text: root.tr("Configure cleanup schedules")
    }
    ComboRow {
        page: root
        icon: "schedule"
        title: root.tr("Run Storage Sense")
        choices: root.care?.cleanTimes ?? []
        value: root.care?.rules.every ?? null
        onPicked: value => root.care.setRule("every", value)
    }
    Repeater {
        model: root.care?.cleanRules ?? []

        ComboRow {
            required property var modelData

            page: root
            icon: ({ thumbnails: "photo_library", caches: "apps", bin: "delete", downloads: "download" })[modelData.key]
            title: modelData.title
            sub: modelData.sub
            choices: root.care.ages
            value: root.care.rules[modelData.key] ?? null
            onPicked: value => root.care.setRule(modelData.key, value)
        }
    }
    SwitchRow {
        page: root
        visible: root.care?.packagesAlone !== null
        icon: "update"
        title: root.tr("Old packages, once a week")
        sub: root.tr("The last three versions stay. Asks for your password")
        on: Boolean(root.care?.packagesAlone)
        onMoved: on => root.care.setPackagesAlone(on)
    }

    Heading {
        page: root
        text: root.tr("What would go now")
    }
    Label {
        page: root
        soft: true
        visible: !root.care?.toClean || root.care.toClean.length === 0
        text: root.care?.toClean ? root.tr("Nothing is old enough.") : root.tr("One moment...")
    }
    Repeater {
        model: root.care?.toClean ?? []

        ValueRow {
            required property var modelData

            page: root
            icon: "draft"
            title: modelData.title
            sub: modelData.names.join(", ") + (modelData.count > modelData.names.length ? "..." : "")
            value: root.care.size(modelData.size)
        }
    }
    ErrorLabel {
        page: root
        text: root.care?.cleanError ?? ""
    }
    PushButton {
        page: root
        enabled: (root.care?.toClean?.length ?? 0) > 0 && !root.care.cleaning
        text: root.care?.cleaning ? root.tr("Removing...") : root.tr("Run Storage Sense now")
        onClicked: root.care.cleanNow()
    }
}
