pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    reloadableId: "calendarState"

    property bool available: false
    property var events: []
    property var extendedEvents: []
    property int extendedDays: 60
    property bool extendedWanted: false
    property date queryStart: new Date()
    property date extendedStart: new Date()

    Process {
        id: _detect
        running: true
        command: ["sh", "-c", "command -v khal >/dev/null 2>&1 && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.available = text.trim() === "yes"
                if (root.available) root.refresh()
            }
        }
    }

    function refresh() {
        if (!root.available || _listProc.running) return
        root.queryStart = new Date()
        _listProc.running = true
    }

    Process {
        id: _listProc
        command: ["khal", "list", "--json", "uid", "--json", "title", "--json", "start-time", "--json", "end-time", "today", "3d"]
        stdout: StdioCollector {
            onStreamFinished: root._parse(text)
        }
    }

    function _parseInto(text, startDate) {
        const result = []
        const lines = text.trim().split("\n").filter(line => line.trim())
        try {
            for (let i = 0; i < lines.length; ++i) {
                const day = new Date(startDate)
                day.setDate(day.getDate() + i)
                for (const event of JSON.parse(lines[i])) {
                    const start = event["start-time"] || ""
                    const end = event["end-time"] || ""
                    result.push({day: I18n.date(day, "yyyy-MM-dd"), title: event.title, uid: event.uid,
                                 time: end && start ? start + "–" + end : start,
                                 allDay: !start})
                }
            }
        } catch (error) {
            console.warn("Could not read calendar output:", error.message)
            return null
        }
        return result
    }

    function _parse(text) {
        const parsed = root._parseInto(text, root.queryStart)
        if (parsed !== null) root.events = parsed
    }

    // Opt-in extended fetch (up to 60 days) used by lg_calendar; leaves `events` (today 3d) untouched.
    function fetchExtended(days) {
        const clamped = Math.max(3, Math.min(60, Math.round(days || 30)))
        root.extendedDays = Math.max(root.extendedDays, clamped)
        root.extendedWanted = true
        if (!root.available || _extendedProc.running) return
        root.extendedStart = new Date()
        _extendedProc.command = ["khal", "list", "--json", "uid", "--json", "title", "--json", "start-time", "--json", "end-time", "today", root.extendedDays + "d"]
        _extendedProc.running = true
    }

    Process {
        id: _extendedProc
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = root._parseInto(text, root.extendedStart)
                if (parsed !== null) root.extendedEvents = parsed
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: root.available
        repeat: true
        onTriggered: {
            root.refresh()
            if (root.extendedWanted) root.fetchExtended(root.extendedDays)
        }
    }
}
