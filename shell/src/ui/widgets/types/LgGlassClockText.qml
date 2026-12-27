// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-glass-text/contents/ui/widget/GlassClockText.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).

import QtQuick

Item {
    id: root

    property int hour12: 12
    property int minute: 0
    property string dayText: ""
    property real fontPixelSize: 96
    property real availableWidth: 0
    property color glyphColor: "#ffffff"
    property real glyphOpacity: 1.0
    property string fontFamily: ""
    property string dayFontFamily: ""
    property int fontWeight: Font.DemiBold
    property var fontVariableAxes: ({})
    property int dayFontWeight: Font.DemiBold
    property var dayFontVariableAxes: ({})
    property real rowGapScale: 0.04

    readonly property string _dayFont: dayFontFamily.length > 0 ? dayFontFamily : fontFamily
    readonly property real _dayFontSize: _effectiveFontSize * 0.22
    readonly property real _letterSpacing: -_effectiveFontSize * 0.02
    readonly property real _gap: _effectiveFontSize * 0.10
    readonly property real _dotDiameter: Math.max(3, Math.round(_effectiveFontSize * 0.11))

    TextMetrics {
        id: hourMetrics
        font.family: root.fontFamily
        font.pixelSize: Math.max(1, root.fontPixelSize)
        font.letterSpacing: -root.fontPixelSize * 0.02
        font.weight: root.fontWeight
        font.variableAxes: root.fontVariableAxes
        text: String(root.hour12)
    }
    TextMetrics {
        id: minMetrics
        font.family: root.fontFamily
        font.pixelSize: Math.max(1, root.fontPixelSize)
        font.letterSpacing: -root.fontPixelSize * 0.02
        font.weight: root.fontWeight
        font.variableAxes: root.fontVariableAxes
        text: root.minute < 10 ? "0" + root.minute : String(root.minute)
    }

    readonly property real _naturalWidth:
        hourMetrics.width + minMetrics.width
        + Math.max(3, Math.round(fontPixelSize * 0.11))
        + 2 * (fontPixelSize * 0.10)
    readonly property real _scale:
        (availableWidth > 0 && _naturalWidth > availableWidth)
            ? availableWidth / _naturalWidth
            : 1
    readonly property real _effectiveFontSize: Math.max(8, fontPixelSize * _scale)

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Column {
        id: column
        anchors.centerIn: parent
        spacing: root._effectiveFontSize * root.rowGapScale

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dayText
            visible: text.length > 0
            color: root.glyphColor
            opacity: root.glyphOpacity
            font.family: root._dayFont
            font.pixelSize: Math.max(6, root._dayFontSize)
            font.letterSpacing: -root._dayFontSize * 0.01
            font.weight: root.dayFontWeight
            font.variableAxes: root.dayFontVariableAxes
            renderType: Text.NativeRendering
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root._gap

            Text {
                id: hourText
                anchors.verticalCenter: parent.verticalCenter
                text: root.hour12
                color: root.glyphColor
                opacity: root.glyphOpacity
                font.family: root.fontFamily
                font.pixelSize: root._effectiveFontSize
                font.letterSpacing: root._letterSpacing
                font.weight: root.fontWeight
                font.variableAxes: root.fontVariableAxes
                renderType: Text.NativeRendering
            }

            Item {
                width: root._dotDiameter
                height: hourText.height
                anchors.verticalCenter: parent.verticalCenter

                Column {
                    anchors.centerIn: parent
                    spacing: root._dotDiameter * 1.4

                    Rectangle {
                        width: root._dotDiameter; height: root._dotDiameter
                        radius: root._dotDiameter / 2
                        color: root.glyphColor; opacity: root.glyphOpacity
                        antialiasing: true
                    }
                    Rectangle {
                        width: root._dotDiameter; height: root._dotDiameter
                        radius: root._dotDiameter / 2
                        color: root.glyphColor; opacity: root.glyphOpacity
                        antialiasing: true
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.minute < 10 ? "0" + root.minute : root.minute
                color: root.glyphColor
                opacity: root.glyphOpacity
                font.family: root.fontFamily
                font.pixelSize: root._effectiveFontSize
                font.letterSpacing: root._letterSpacing
                font.weight: root.fontWeight
                font.variableAxes: root.fontVariableAxes
                renderType: Text.NativeRendering
            }
        }
    }
}
