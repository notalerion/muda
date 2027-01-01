import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Caelestia.Models

QtObject {
    property ShellScreen screen
    property bool isWindow
    property bool animatingContainer
    property int currentPageIdx
    property var subPageIdxStack: []
    property bool searchOpen
    property string searchText

    // The page before was left with the keyboard: it goes on in the new one
    property bool intoPage

    property string selectedWallpaperCategory
    property BluetoothDevice selectedBtDevice
    property Program selectedApp
    property string editingVpn
    property string selectedNetworkSsid
    property string selectedEthernetInterface

    function openNetwork(ssid: string, card: string): void {
        selectedNetworkSsid = ssid;
        selectedEthernetInterface = card;
        openSubPage("network/ConnectionPage.qml");
    }
    property int selectedUser: -1
    property string newPicture
    property string selectedSecret
    property string selectedVolume
    property string nearDevice

    signal close
    signal subPageOpened(page: var)
    signal subPageClosed

    function openSubPage(page: var): void {
        subPageIdxStack = [...subPageIdxStack, page];
        subPageOpened(page);
    }

    function closeSubPage(): void {
        subPageClosed();
        subPageIdxStack = subPageIdxStack.slice(0, -1);
    }

    property var openForm: null

    // Where go() came from, for a style with a back arrow
    property var history: []
    property int arrivalDepth
    readonly property bool canGoBack: subPageIdxStack.length > arrivalDepth || history.length > 0

    function go(idx: int, sub = -1): void {
        history = [...history.slice(-19), {
                idx: currentPageIdx,
                subs: [...subPageIdxStack],
                depth: arrivalDepth
            }];
        show(idx, sub === -1 ? [] : [sub]);
        arrivalDepth = subPageIdxStack.length;
    }

    function goBack(): void {
        if (subPageIdxStack.length > arrivalDepth) {
            closeSubPage();
        } else if (history.length > 0) {
            const last = history[history.length - 1];
            history = history.slice(0, -1);
            show(last.idx, last.subs);
            arrivalDepth = Math.min(last.depth, subPageIdxStack.length);
        }
    }

    // A new page reads the stack when it loads; the open page is told step by step
    function show(idx: int, subs: var): void {
        if (idx !== currentPageIdx) {
            currentPageIdx = idx;
            subPageIdxStack = [...subs];
            return;
        }
        while (subPageIdxStack.length > 0)
            closeSubPage();
        for (const sub of subs)
            openSubPage(sub);
    }

    onCurrentPageIdxChanged: subPageIdxStack = []
}
