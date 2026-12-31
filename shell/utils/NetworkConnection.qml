pragma Singleton

import QtQuick
import qs.services

QtObject {
    function handleConnect(network, onPasswordNeeded): void {
        // School or company: user name and password in a window of its own
        if (network.security.includes("802.1X") && !Nmcli.savedProfile(network.ssid)) {
            NetworkSignIn.show(network.ssid, "", false);
            return;
        }
        const ssid = network.ssid;
        Nmcli.joinWifi(ssid, "", result => {
            if (result.needsPassword)
                onPasswordNeeded?.();
            else if (!result.success)
                NetworkSignIn.tellFailure(ssid, result.kind);
        });
    }
}
