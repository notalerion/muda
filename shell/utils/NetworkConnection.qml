pragma Singleton

import QtQuick
import qs.services

QtObject {
    function handleConnect(ssid: string, onPasswordNeeded: var): void {
        // School or company: user name and password in a window of its own
        if (Nmcli.networks.find(n => n.ssid === ssid)?.security.includes("802.1X") && !Nmcli.savedProfile(ssid)) {
            NetworkSignIn.show(ssid, "", false);
            return;
        }
        Nmcli.joinWifi(ssid, "", result => {
            if (result.needsPassword)
                onPasswordNeeded?.();
            else if (!result.success)
                NetworkSignIn.tellFailure(ssid, result.kind);
        });
    }
}
