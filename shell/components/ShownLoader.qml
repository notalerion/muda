// From: widgets/notifs/NotifItem.qml and modules/bar/popouts/Wrapper.qml, where each had its own
import QtQuick

Loader {
    id: root

    required property bool shouldBeActive

    active: false
    opacity: 0

    // Makes the loader load on the same frame shouldBeActive becomes true, which ensures size is set
    states: State {
        name: "active"
        when: root.shouldBeActive

        PropertyChanges {
            root.opacity: 1
            root.active: true
        }
    }

    transitions: [
        Transition {
            from: ""
            to: "active"

            SequentialAnimation {
                PropertyAction {
                    property: "active"
                }
                Anim {
                    type: Anim.DefaultEffects
                    property: "opacity"
                }
            }
        },
        Transition {
            from: "active"
            to: ""

            SequentialAnimation {
                Anim {
                    type: Anim.DefaultEffects
                    property: "opacity"
                }
                PropertyAction {
                    property: "active"
                }
            }
        }
    ]
}
