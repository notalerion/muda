import QtQuick
import Quickshell
import Quickshell.Bluetooth

QtObject {
    property ShellScreen screen
    property bool isWindow
    property bool animatingContainer
    property int currentPageIdx
    property list<int> subPageIdxStack
    property bool searchOpen
    property string searchText
    // A page of the style did not load: show ours, not its replacement again
    property bool plainPages

    // The page before was left with the keyboard: it goes on in the new one
    property bool intoPage

    property string selectedWallpaperCategory
    property BluetoothDevice selectedBtDevice
    property DesktopEntry selectedApp
    property int editingVpnIndex: -1
    property string selectedNetworkSsid
    property string selectedEthernetInterface
    property bool networkDetailsFromSaved
    property int selectedUser: -1
    property string newPicture
    property string selectedSecret
    property string selectedVolume
    property string nearDevice

    signal close
    signal subPageOpened(idx: int)
    signal subPageClosed

    function openSubPage(idx: int): void {
        subPageIdxStack.push(idx);
        subPageOpened(idx);
    }

    function closeSubPage(): void {
        subPageClosed();
        subPageIdxStack.pop();
    }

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
        show(idx, sub < 0 ? [] : [sub]);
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
    function show(idx: int, subs: list<int>): void {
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

    onCurrentPageIdxChanged: subPageIdxStack.length = 0
}
