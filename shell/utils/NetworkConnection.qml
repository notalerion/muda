pragma Singleton

import QtQuick
import qs.services

QtObject {
    function handleConnect(network, onPasswordNeeded): void {
        // School or company: user name and password in a window of its own
        if (network.security.includes("802.1X") && !Nmcli.hasSavedProfile(network.ssid)) {
            NetworkSignIn.show(network.ssid, "", false);
            return;
        }
        Nmcli.joinWifi(network.ssid, "", result => {
            if (result.needsPassword)
                onPasswordNeeded?.();
        });
    }
}
