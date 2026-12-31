// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick
import "steps.js" as Steps

Column {
    id: page

    required property var app

    spacing: 12

    Repeater {
        model: app.usable.length > 1 || app.usable.length && !app.home ? app.disks : []

        DiskCard {
            app: page.app
            off: !!modelData.whole && !!modelData.beside
            chosen: !off && modelData.serial === app.homeId
            onPicked: {
                app.homeSerial = modelData.serial;
                Qt.callLater(app.showEnd);
            }
        }
    }
    // Nowhere to go: each disk with its reason
    Choice {
        fixed: true
        visible: !app.usable.length
        title: T.tr(!app.found && !app.blind ? "Looking at the disks…" : app.blind || app.disks.length ? "None of the disks can be used" : "No disk was found")
        text: app.blind ? T.tr(app.blind) : app.disks.map(d => `${app.called(d)}: ${T.tr(d.whole || d.beside)}`).join("\n")
        chosen: true
        mark: "!"
    }
    Choice {
        visible: !!app.home && !app.home.empty
        title: T.tr(app.home?.windows ? "Beside Windows" : "Beside what is there")
        text: !app.canBeside && app.mayShrink ? T.tr("There is no free space of 60 GB or more on this disk.") : app.canBeside ? T.tr(app.shrink ? "Windows gets smaller by %1 and keeps its files. You choose at every start." : app.home.windows ? "Windows and all your files stay. Uses the %1 that are free. You choose at every start." : "All files stay. Uses the %1 that are free. You choose at every start.", app.human(app.room * 1e9)) : app.home?.gaps.length === 0 || app.room < 60 ? T.tr("There is no free space of 60 GB or more on this disk, and Muda never makes other parts smaller by itself.") : T.tr(app.home?.beside ?? "")
        chosen: !app.custom && app.beside && app.canBeside
        off: !app.canBeside
        onPicked: {
            app.custom = false;
            app.beside = true;
        }

        Words {
            visible: text !== "" && !app.canBeside && app.room < 60 && !!app.home?.windows
            y: 10
            width: parent.width
            text: app.mayShrink && !app.space?.why && !app.cramped ? "" : (app.space?.why || app.cramped || app.big?.cannot.resize ? T.tr(app.space?.why || app.cramped || app.big.cannot.resize) + ".  " : "") + T.tr("To make space:  1. Start Windows.  2. Right-click Start, Disk Management.  3. Right-click C:, Shrink Volume, at least 60000 MB.  4. Leave the new space empty and start this USB again.")
            font.pixelSize: 14
        }
        Link {
            visible: !app.canBeside && app.mayShrink && !app.space?.why && !app.cramped
            y: 10
            text: T.tr(app.measuring ? "Looking how small Windows can get. This takes up to a minute" : "Make room for me: Windows gets smaller, its files stay")
            onClicked: {
                if (app.measuring)
                    return;
                app.custom = false;
                app.beside = true;
                const home = app.homeId;
                app.measure(app.home, app.big, told => {
                    if (app.homeId !== home)
                        return;
                    app.space = told;
                    if (app.spare >= 60e9) {
                        app.size = Math.max(60, Math.floor(app.spare / 2e9));
                        app.shrink = app.size * 1e9 + 2 * Steps.MIB;
                    } else if (!told.why)
                        app.cramped = "There is not enough free space in Windows for that";
                });
            }
        }
        Column {
            visible: app.canBeside
            width: parent.width

            DiskBar {
                parts: app.beside ? app.diskOne : [app.there, { name: T.tr("Free"), size: app.room, tone: "#333336" }]
            }
            Item {
                width: 1
                height: 10
            }
            Words {
                visible: app.shrink > 0
                width: parent.width
                bottomPadding: 10
                text: T.tr(Steps.danger(app.big)) + "."
                font.pixelSize: 14
            }
            Slide {
                visible: !app.custom && app.beside && (app.room > 60 || app.shrink > 0)
                from: 60
                to: app.shrink ? Math.floor(app.spare / 1e9) : app.room
                value: app.taken
                onMoved: v => {
                    app.size = v;
                    if (app.shrink)
                        app.shrink = v * 1e9 + 2 * Steps.MIB;
                }
            }
        }
    }
    Choice {
        visible: !!app.home
        off: !!app.home?.whole
        title: T.tr("Use the whole disk")
        text: app.home?.whole ? T.tr(app.home.whole) : app.home?.empty ? T.tr("It is empty") : T.tr(app.home?.windows ? "Erases Windows and everything else." : "Erases everything on it.") + " " + app.content(app.home)
        chosen: !app.custom && !app.beside
        onPicked: {
            app.shrink = 0;
            app.custom = app.beside = false;
        }

        DiskBar {
            visible: !app.home?.whole
            parts: [{ name: "Muda", size: app.all, mine: true, tone: "#ffffff" }]
        }
    }
    Choice {
        title: T.tr("Advanced")
        text: T.tr("Every disk and every part by hand, for who knows them.")
        chosen: app.custom
        onPicked: {
            app.shrink = 0;
            app.custom = true;
        }
    }
    Words {
        topPadding: 4
        visible: !!app.home
        text: T.tr("Disk %1", 1) + ":  " + app.called(app.home)
        color: "#c4c4c8"
    }
}
