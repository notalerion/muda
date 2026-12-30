// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Editor.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../../../styles/nothing/glyph"

Item {
    id: mk
    property var m: null
    readonly property var kinds: ({ pen: pen, arrow: arrow, rect: rectC, blur: blur, text: word })
    property Item src: null
    readonly property string kind: m?.k ?? ""
    readonly property real x0: m ? Math.min(m.x1 ?? 0, m.x2 ?? 0) : 0
    readonly property real y0: m ? Math.min(m.y1 ?? 0, m.y2 ?? 0) : 0
    readonly property real w0: m ? Math.abs((m.x2 ?? 0) - (m.x1 ?? 0)) : 0
    readonly property real h0: m ? Math.abs((m.y2 ?? 0) - (m.y1 ?? 0)) : 0

    Loader {
        active: mk.kind !== ""
        sourceComponent: mk.kinds[mk.kind] ?? null
    }

    Component {
        id: pen
        Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: mk.m?.c ?? "transparent"
                strokeWidth: mk.m?.w ?? 1
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: mk.m?.pts ?? [] }
            }
        }
    }
    Component {
        id: arrow
        Shape {
            id: ar
            readonly property real x1: mk.m?.x1 ?? 0
            readonly property real y1: mk.m?.y1 ?? 0
            readonly property real x2: mk.m?.x2 ?? 0
            readonly property real y2: mk.m?.y2 ?? 0
            readonly property real a: Math.atan2(y2 - y1, x2 - x1)
            readonly property real hl: (mk.m?.w ?? 1) * 4
            readonly property point base: Qt.point(x2 - Math.cos(a) * hl * 0.8, y2 - Math.sin(a) * hl * 0.8)
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: mk.m?.c ?? "transparent"
                strokeWidth: mk.m?.w ?? 1
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathPolyline { path: [Qt.point(ar.x1, ar.y1), ar.base] }
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: mk.m?.c ?? "transparent"
                PathPolyline {
                    path: [Qt.point(ar.x2, ar.y2),
                           Qt.point(ar.x2 - Math.cos(ar.a - 0.45) * ar.hl, ar.y2 - Math.sin(ar.a - 0.45) * ar.hl),
                           Qt.point(ar.x2 - Math.cos(ar.a + 0.45) * ar.hl, ar.y2 - Math.sin(ar.a + 0.45) * ar.hl),
                           Qt.point(ar.x2, ar.y2)]
                }
            }
        }
    }
    Component {
        id: rectC
        Rectangle {
            readonly property real sw: mk.m?.w ?? 1
            x: mk.x0 - sw / 2
            y: mk.y0 - sw / 2
            width: mk.w0 + sw
            height: mk.h0 + sw
            color: "transparent"
            border { width: sw; color: mk.m?.c ?? "transparent" }
        }
    }
    Component {
        id: blur
        ShaderEffectSource {
            id: blurSrc
            readonly property real px: (mk.m?.w ?? 3) * 3
            visible: mk.w0 >= 1 && mk.h0 >= 1
            x: mk.x0
            y: mk.y0
            width: mk.w0
            height: mk.h0
            live: false
            sourceItem: visible ? mk.src : null
            sourceRect: Qt.rect(mk.x0, mk.y0, Math.max(1, mk.w0), Math.max(1, mk.h0))
            textureSize: Qt.size(Math.max(1, Math.ceil(mk.w0 / px)), Math.max(1, Math.ceil(mk.h0 / px)))
            smooth: false
            Component.onCompleted: if (visible) scheduleUpdate()
            onSourceItemChanged: if (sourceItem) scheduleUpdate()
            onSourceRectChanged: if (visible) scheduleUpdate()
            onTextureSizeChanged: if (visible) scheduleUpdate()
        }
    }
    Component {
        id: word
        Text {
            x: mk.m?.x ?? 0
            y: mk.m?.y ?? 0
            text: mk.m?.t ?? ""
            font { family: Theme.ui; pixelSize: mk.m?.s ?? 24; weight: Font.DemiBold }
            color: mk.m?.c ?? "#FFFFFF"
            style: Text.Outline
            styleColor: mk.m && Qt.colorEqual(mk.m.c, "#000000") ? "#FFFFFF" : "#000000"
        }
    }
}
