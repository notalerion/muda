import QtQuick

// Deliberate QML error for testing engine-owned lock fallback to built-in content.
IntentionalBrokenLockContent {
    required property var tokens
}
