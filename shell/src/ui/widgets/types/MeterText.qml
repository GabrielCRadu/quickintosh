import QtQuick

Text {
    required property MeterBase card
    property real points: 16
    property bool subtle: false
    x: card.inset * card.unit
    width: card.inner * card.unit
    color: subtle ? card.secondary : card.textColor
    font {
        family: card.typeface
        weight: subtle ? Font.Medium : Font.DemiBold
        pixelSize: points * card.unit
    }
    elide: Text.ElideRight
    renderType: Text.CurveRendering
    verticalAlignment: Text.AlignVCenter
}
