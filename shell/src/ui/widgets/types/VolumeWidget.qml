import QtQuick
import Quickshell.Services.Pipewire
import qs.services
import qs.ui.widgets

MeterBase {
    id: volume
    readonly property var output: Pipewire.defaultAudioSink
    readonly property var audio: output?.audio || null
    readonly property real gain: audio && !audio.muted ? audio.volume : 0
    readonly property real rowTop: tall ? 118 : 22
    readonly property real sliderY: tall ? 332 : wide ? 136 : 152
    readonly property real labelX: inset + (wide ? 58 : 0)
    readonly property real labelWidth: inner - (wide ? 178 : 0)

    PwObjectTracker { objects: volume.output ? [volume.output] : [] }
    function setLevel(value) {
        if (!audio) return
        audio.muted = false
        audio.volume = Math.min(1, Math.max(0, value))
    }
    function toggleMute() {
        if (audio) audio.muted = !audio.muted
    }

    ExtraABtn {
        id: speaker
        x: volume.inset * volume.unit
        y: volume.rowTop * volume.unit
        width: volume.unit * (volume.tall ? 130 : 46)
        height: width
        xglyph: "speaker"
        level: volume.gain <= 0 ? 0 : volume.gain < .5 ? 1 : 2
        col: volume.actionColor
        fillColor: volume.actionFill
        gw: volume.unit * (volume.tall ? 56 : 24)
        gh: gw
        onClicked: volume.toggleMute()
    }

    component Label: MeterText {
        card: volume
        x: volume.labelX * volume.unit
        width: volume.labelWidth * volume.unit
    }
    Label {
        text: I18n.tr("Volume")
        y: volume.unit * (volume.compact ? 84 : volume.wide ? 20 : 21)
        height: volume.unit * (volume.tall ? 30 : 28)
        points: volume.tall ? 22 : 20
    }
    Label {
        text: volume.audio ? volume.output.description || volume.output.name : ""
        y: volume.unit * (volume.compact ? 112 : volume.wide ? 48 : 52)
        height: volume.unit * (volume.tall ? 24 : 22)
        points: volume.tall ? 16 : 15
        subtle: true
    }
    MeterText {
        card: volume
        readonly property real offset: volume.compact ? 52 : volume.tall ? 144 : volume.inner - 110
        x: (volume.inset + offset) * volume.unit
        y: speaker.y
        width: (volume.inner - offset) * volume.unit
        height: speaker.height
        horizontalAlignment: Text.AlignRight
        points: volume.compact ? 24 : volume.wide ? 26 : 56
        text: volume.audio?.muted ? I18n.tr("Muted") : Math.round(volume.gain * 100) + "%"
    }
    component Endpoint: ExtraAGlyph {
        visible: !volume.compact
        kind: "speaker"
        color: volume.secondary
        width: 22 * volume.unit
        height: width
        y: (volume.sliderY + 2) * volume.unit
    }
    Endpoint { level: 0; x: volume.inset * volume.unit }
    Endpoint { level: 2; x: (volume.span - volume.inset - 22) * volume.unit }
    ExtraASlider {
        readonly property int margin: volume.compact ? 9 : 35
        u: volume.unit
        x: margin * u
        y: volume.sliderY * u
        width: (volume.span - 2 * margin) * u
        enabled: !!volume.audio
        value: Math.min(1, Math.max(0, volume.gain))
        fillColor: volume.ink(.58, .50)
        trackColor: volume.ink(.14, .10)
        onMoved: value => volume.setLevel(value)
    }
}
