// SPDX-License-Identifier: GPL-3.0-or-later
// From: NetworkSignIn.qml of windows and nothing and shell/modules/signin/SignInContent.qml, where each had its own
// The form of the sign-in window without a look: what is asked, what may be sent and when, and the way out of a certificate
// that nobody knows. The style binds its fields to it and shows those of `asks`. sign: services/NetworkSignIn.qml of the shell
import QtQuick

QtObject {
    id: root

    property var sign: null

    property string user: ""
    property string password: ""
    property string keyPassword: ""
    property string domain: ""
    property string anonymous: ""
    // "" (automatic), peap, ttls or tls; inside of ttls mschapv2 or pap
    property string method: ""
    property string inner: "mschapv2"
    property string ca: ""
    property string key: ""
    property bool automatic: true
    property bool more: false

    readonly property bool asksTrust: root.sign?.kind === "certificate"
    readonly property var certificate: root.sign?.certificate ?? null
    readonly property var cat: root.sign?.cat ?? null
    readonly property bool byCertificate: (root.cat?.method ?? root.method) === "tls"
    readonly property var asks: ({
            user: !root.byCertificate || !root.cat,
            password: !root.byCertificate && root.cat?.needsPassword !== false,
            key: root.byCertificate && !root.cat,
            keyPassword: root.byCertificate && root.cat?.needsKeyPassword !== false,
            anonymous: !root.byCertificate && !root.cat,
            domain: !(root.cat?.domains?.length > 0),
            method: !root.cat
        })
    readonly property string userHint: root.cat?.suffix ? `name@${root.cat.suffix.replace(/^@/, "")}` : ""
    readonly property string domainHint: root.user.includes("@") ? root.user.split("@").pop() : "school.edu"
    readonly property bool good: {
        if (!root.byCertificate)
            return (root.user !== "" || Boolean(root.cat?.user)) && (root.password !== "" || !root.asks.password);
        return root.cat ? !root.cat.needsKeyPassword || root.keyPassword !== "" : root.key !== "" && root.user !== "";
    }

    signal named(server: string)

    function fileName(path: string): string {
        return path.split("/").pop();
    }

    function choose(method: string, inner = "mschapv2"): void {
        root.method = method;
        root.inner = inner;
    }

    function settle(): void {
        switch (root.certificate?.problem) {
        case "domain":
            root.sign.kind = "";
            root.more = true;
            break;
        case "name":
            root.named(root.certificate.server);
            root.send();
            break;
        default:
            root.sign.pickFile("certificate", path => {
                root.ca = path;
                root.send();
            });
        }
    }

    function send(): void {
        root.submit(root.ca !== "" ? "file" : "");
    }

    function sendUnchecked(): void {
        root.submit("none");
    }

    function submit(trust: string): void {
        if (!root.good || root.sign.busy)
            return;
        root.sign.submit({
            user: root.user.trim(),
            password: root.password,
            method: root.method,
            inner: root.inner,
            anonymous: root.anonymous.trim(),
            domain: root.domain.trim(),
            trust,
            ca: root.ca,
            key: root.key,
            keyPassword: root.keyPassword,
            autoconnect: root.automatic
        });
    }
}
