import QtQuick
import qs.services
import qs.ui.widgets

MeterBase {
    id: focusCard
    readonly property bool work: PomodoroState.phase === "work"
    readonly property color accent: work ? "#ff453a" : "#30d158"
    readonly property real duration: PomodoroState._phaseDurationMs(PomodoroState.phase)
    readonly property real diameter: compact ? 112 : wide ? 136 : 250
    readonly property real ringLeft: wide ? inset : (span - diameter) / 2
    readonly property real ringTop: wide ? (depth - diameter) / 2 : compact ? 16 : 36
    readonly property real midpoint: ringTop + diameter / 2
    readonly property real side: ringLeft + diameter + 26
    readonly property real button: tall ? 64 : 46
    readonly property real origin: wide ? side : span / 2 - (compact ? 52 : 112)

    ExtraARing {
        x: focusCard.ringLeft * focusCard.unit
        y: focusCard.ringTop * focusCard.unit
        width: focusCard.diameter * focusCard.unit
        height: width
        lineWidth: focusCard.unit * (focusCard.tall ? 10 : 7)
        tint: focusCard.accent
        trackColor: focusCard.track
        showValue: false
        percent: focusCard.duration > 0
            ? 100 * Math.min(1, Math.max(0, 1 - PomodoroState.remainingMs / focusCard.duration)) : 0
    }

    component Center: MeterText {
        required property real padding
        card: focusCard
        horizontalAlignment: Text.AlignHCenter
        x: (focusCard.ringLeft + focusCard.diameter * padding) * card.unit
        width: focusCard.diameter * (1 - padding * 2) * card.unit
    }
    Center {
        padding: .12
        y: (focusCard.midpoint - (focusCard.tall ? 54 : focusCard.wide ? 36 : 30)) * focusCard.unit
        height: (focusCard.tall ? 28 : 20) * focusCard.unit
        text: focusCard.work ? I18n.tr("Focus") : I18n.tr("Break")
        points: focusCard.tall ? 21 : 14
        color: focusCard.accent
    }
    Center {
        padding: .10
        y: (focusCard.midpoint - (focusCard.tall ? 24 : focusCard.wide ? 14 : 10)) * focusCard.unit
        height: (focusCard.tall ? 66 : focusCard.wide ? 40 : 34) * focusCard.unit
        text: TimerState.formatRemaining(PomodoroState.remainingMs)
        font.weight: Font.Light
        points: focusCard.tall ? 58 : focusCard.wide ? 34 : 28
    }
    MeterText {
        card: focusCard
        visible: !card.compact
        x: (card.wide ? focusCard.side : card.inset) * card.unit
        width: (card.wide ? card.span - card.inset - focusCard.side : card.inner) * card.unit
        y: card.unit * (card.wide ? 30 : 308)
        height: 24 * card.unit
        horizontalAlignment: card.wide ? Text.AlignLeft : Text.AlignHCenter
        subtle: true
        text: {
            const count = PomodoroState.cyclesBeforeLongBreak
            return I18n.tr("Cycle %1 of %2").replace("%1", 1 + PomodoroState.cyclesCompleted % count).replace("%2", count)
        }
    }

    component Action: ExtraABtn {
        required property int slotIndex
        x: (focusCard.origin + slotIndex * (focusCard.button + 16)) * focusCard.unit
        y: (focusCard.compact ? 142 : focusCard.wide ? 100 : 350) * focusCard.unit
        width: focusCard.button * focusCard.unit
        height: width
        fillColor: focusCard.actionFill
        col: focusCard.actionColor
        gw: (focusCard.tall ? 28 : 20) * focusCard.unit
        gh: gw
    }
    Action {
        slotIndex: 0
        col: focusCard.accent
        fillColor: Qt.rgba(col.r, col.g, col.b, focusCard.night ? .30 : .22)
        glyph: PomodoroState.running ? "pause" : "play"
        gw: focusCard.unit * (focusCard.tall ? 26 : 19)
        gh: focusCard.unit * (focusCard.tall ? 30 : 22)
        onClicked: PomodoroState.running ? PomodoroState.pause() : PomodoroState.start()
    }
    Action {
        slotIndex: 1
        visible: !focusCard.compact
        glyph: "next"
        gh: focusCard.unit * (focusCard.tall ? 24 : 18)
        onClicked: PomodoroState.skip()
    }
    Action {
        slotIndex: focusCard.compact ? 1 : 2
        xglyph: "reset"
        onClicked: PomodoroState.reset()
    }
}
