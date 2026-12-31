pragma Singleton

import QtQuick
import Quickshell
import Caelestia
import qs.components
import qs.services

Singleton {
    property ShellRoot shellRoot

    function anySidebarOpen(): bool {
        return states.instances.some(s => s.sidebar);
    }

    function ofScreen(all: var, screen: ShellScreen): var {
        return all.instances.find(s => s.modelData === screen) ?? null;
    }

    function ofFocused(all: var): var {
        const mon = Hypr.focusedMonitor;
        return all.instances.find(s => Hypr.monitorFor(s.modelData) === mon) ?? null;
    }

    function forScreen(screen: ShellScreen): ScreenState {
        return ofScreen(states, screen);
    }

    function forActive(): ScreenState {
        return ofFocused(states);
    }

    function componentsFor(screen: ShellScreen): Components {
        return ofScreen(components, screen);
    }

    function componentsForActive(): Components {
        return ofFocused(components);
    }

    Variants {
        id: states

        model: Screens.screens

        ScreenState {}
    }

    Variants {
        id: components

        model: Screens.screens

        Components {}
    }

    component Components: QtObject {
        required property ShellScreen modelData

        property var background
        property var rootWindow
        property var interactionWrapper
        property var bar
        property var panels

        function find(name: string, rootItem: Item): var {
            return CUtils.findChild(rootItem ?? rootWindow?.contentItem, name);
        }

        function findAll(name: string, rootItem: Item): var {
            return CUtils.findChildren(rootItem ?? rootWindow?.contentItem, name);
        }

        function findMatching(pattern: string, rootItem: Item): var {
            return CUtils.findChildrenMatching(rootItem ?? rootWindow?.contentItem, pattern);
        }
    }

    component ComponentRef: QtObject {
        required property ShellScreen screen
        required property string slot
        required property var component

        readonly property QtObject target: ShellState.componentsFor(screen)

        onTargetChanged: {
            if (target)
                target[slot] = component;
        }
        Component.onDestruction: {
            if (target && target[slot] === component)
                target[slot] = null;
        }
    }
}
