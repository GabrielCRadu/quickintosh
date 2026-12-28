// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/timer/contents/ui/widget/CylinderPicker.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).

import QtQuick

Item {
    id: root

    property int count: 60
    property int currentIndex: 0
    property string label: ""
    property string fontFamily: ""
    property color textColor: "#ffffff"
    property color separatorColor: "#ffffff"
    property string labelFontFamily: ""
    property int fontWeight: Font.Medium
    property real fontSizeScale: 0.72

    readonly property real _itemHeight: Math.max(12, height / 5)
    readonly property real _visibleRadius: Math.max(1, height / 2)
    readonly property real _maxAngle: Math.PI / 2.2

    property real _scrollY: currentIndex * _itemHeight
    property bool _externalSet: false
    // The unit stands outside the drum.
    readonly property real labelRoom: unit.implicitWidth + unit.anchors.leftMargin

    implicitWidth: 80
    implicitHeight: 180

    function setIndex(idx) {
        idx = Math.max(0, Math.min(idx, count - 1))
        snapAnim.stop()
        momentumAnim.stop()
        _scrollY = idx * _itemHeight
        _externalSet = true
        currentIndex = idx
        _externalSet = false
    }

    on_ItemHeightChanged: {
        snapAnim.stop()
        momentumAnim.stop()
        _scrollY = currentIndex * _itemHeight
    }

    onCurrentIndexChanged: {
        if (_externalSet) return
        const target = currentIndex * _itemHeight
        if (Math.abs(_scrollY - target) > 0.5) {
            snapAnim.stop()
            momentumAnim.stop()
            _scrollY = target
        }
    }

    function _snapToNearest() {
        let target = Math.round(_scrollY / _itemHeight) * _itemHeight
        target = Math.max(0, Math.min(target, (count - 1) * _itemHeight))
        snapAnim.to = target
        snapAnim.restart()
    }

    NumberAnimation {
        id: snapAnim
        target: root
        property: "_scrollY"
        duration: 220
        easing.type: Easing.OutCubic
        onFinished: {
            root._externalSet = true
            root.currentIndex = Math.round(root._scrollY / root._itemHeight)
            root._externalSet = false
        }
    }

    NumberAnimation {
        id: momentumAnim
        target: root
        property: "_scrollY"
        duration: 320
        easing.type: Easing.OutCubic
        onFinished: root._snapToNearest()
    }

    Item {
        id: drumArea
        anchors.fill: parent
        clip: true

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                const delta = -event.angleDelta.y / 120.0
                snapAnim.stop()
                momentumAnim.stop()
                let newY = root._scrollY + delta * root._itemHeight * 0.8
                newY = Math.max(0, Math.min(newY, (root.count - 1) * root._itemHeight))
                root._scrollY = newY
                snapTimer.restart()
            }
        }

        Timer {
            id: snapTimer
            interval: 120
            repeat: false
            onTriggered: root._snapToNearest()
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real _lastY: 0
            property real _velocity: 0
            property real _prevY: 0

            onPressed: function(mouse) {
                snapAnim.stop()
                momentumAnim.stop()
                snapTimer.stop()
                _lastY = mouse.y
                _prevY = mouse.y
                _velocity = 0
            }
            onPositionChanged: function(mouse) {
                const dy = _lastY - mouse.y
                _velocity = _prevY - mouse.y
                _prevY = _lastY
                _lastY = mouse.y
                let newY = root._scrollY + dy
                newY = Math.max(0, Math.min(newY, (root.count - 1) * root._itemHeight))
                root._scrollY = newY
            }
            onReleased: {
                const momentum = _velocity * 5
                let dest = root._scrollY + momentum
                dest = Math.max(0, Math.min(dest, (root.count - 1) * root._itemHeight))
                if (Math.abs(momentum) > root._itemHeight * 0.3) {
                    momentumAnim.from = root._scrollY
                    momentumAnim.to = dest
                    momentumAnim.restart()
                } else {
                    root._snapToNearest()
                }
            }
        }

        Repeater {
            model: root.count
            delegate: Item {
                id: delegateItem
                required property int index
                readonly property real _rawOffset: (index * root._itemHeight) - root._scrollY
                readonly property real _angle: (_rawOffset / root._visibleRadius) * root._maxAngle
                readonly property real _cosA: Math.cos(_angle)
                readonly property real _itemScale: Math.pow(Math.max(0, _cosA), 0.6)
                readonly property real _itemY: root.height / 2 + Math.sin(_angle) * root._visibleRadius - height / 2

                visible: Math.abs(_angle) < Math.PI / 2
                width: root.width
                height: root._itemHeight
                y: _itemY
                opacity: Math.max(0, Math.pow(_cosA, 2.5))

                transform: Scale {
                    origin.x: delegateItem.width / 2
                    origin.y: delegateItem.height / 2
                    xScale: delegateItem._itemScale
                    yScale: delegateItem._itemScale
                }

                Text {
                    anchors.centerIn: parent
                    text: index < 10 ? "0" + index : String(index)
                    color: root.textColor
                    font.family: root.fontFamily
                    font.pixelSize: Math.max(8, root._itemHeight * root.fontSizeScale)
                    font.weight: root.fontWeight
                    font.features: ({ "tnum": 1 })
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 - root._itemHeight / 2 - 1
            width: parent.width * 0.85
            height: 1
            color: root.separatorColor
            opacity: 0.20
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 + root._itemHeight / 2
            width: parent.width * 0.85
            height: 1
            color: root.separatorColor
            opacity: 0.20
        }
    }

    Text {
        id: unit
        anchors {
            left: drumArea.right
            leftMargin: 6
            verticalCenter: drumArea.verticalCenter
        }
        text: root.label
        color: root.textColor
        opacity: 0.45
        font.family: root.labelFontFamily !== "" ? root.labelFontFamily : root.fontFamily
        font.pixelSize: Math.max(8, root._itemHeight * 0.52)
        font.weight: Font.Normal
    }
}
