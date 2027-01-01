// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// What each job of shell/assets/programs.json is called
QtObject {
    id: root

    property var page: null
    readonly property var list: [
        { role: "web-browser", title: tr("Web browser") },
        { role: "mail", title: tr("Email") },
        { role: "files", title: tr("File manager") },
        { role: "terminal", title: tr("Terminal") },
        { role: "music", title: tr("Music") },
        { role: "video", title: tr("Video player") },
        { role: "photos", title: tr("Photo viewer") },
        { role: "camera", title: tr("Camera") },
        { role: "calendar", title: tr("Calendar") },
        { role: "clock", title: tr("Clock") },
        { role: "weather", title: tr("Weather") },
        { role: "text-editor", title: tr("Text editor") },
        { role: "pdf", title: tr("PDF reader") },
        { role: "archives", title: tr("Compressed files") },
        { role: "calculator", title: tr("Calculator") },
        { role: "sound", title: tr("Sound settings") }
    ].filter(j => root.page?.sys?.roles?.[j.role])

    function tr(text: string): string {
        return root.page?.tr(text) ?? text;
    }
}
