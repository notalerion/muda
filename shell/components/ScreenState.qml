import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property string launcherStart
    property bool dashboard
    property bool utilities
    property bool sidebar

    // Dashboard state
    property int dashboardTab
    property int dashboardMonthsAway
    property bool dashboardTyping // a page with fields to write in

    signal dashboardKeysWanted
}
