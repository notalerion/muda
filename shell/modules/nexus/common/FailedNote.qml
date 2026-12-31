// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at PlaceholderComp of PageCompRegistry.qml (a page that comes some day) and at NoteText.qml, which draws this
import QtQuick.Layouts
import Caelestia.I18n
import qs.modules.nexus

ColumnLayout {
    id: root

    required property int page
    property bool inside: false
    readonly property string label: PageRegistry.pages[page]?.label ?? SettingsKit.kit?.table?.pageTitle?.(page) ?? ""

    NoteText {
        bad: true
        text: (root.inside ? Tr.tr("This page of %1 could not be opened. The others work.") : Tr.tr("The page %1 could not be opened. The others work.")).arg(root.label)
    }

    NoteText {
        text: Tr.tr("What went wrong is written on the page Diagnostics.")
    }
}
