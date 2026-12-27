// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/WorldClock.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Uses Python standard-library zoneinfo (real IANA DST tables) once per minute to cache
// per-city UTC offsets; hands sweep smoothly locally with zero per-second subprocesses.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "lgZoneCache.js" as ZoneCache

Item {
    id: root

    property var cities: []
    property bool needsSeconds: true
    property bool active: true
    property var simulatedDate: null

    readonly property var defaultCities: [
        { name: "Cupertino", tz: "America/Los_Angeles", code: "CUP" },
        { name: "Tokyo",     tz: "Asia/Tokyo",          code: "TYO" },
        { name: "Sydney",    tz: "Australia/Sydney",    code: "SYD" },
        { name: "Paris",     tz: "Europe/Paris",        code: "PAR" }
    ]

    readonly property var _effectiveCities: (cities && cities.length > 0) ? cities : defaultCities
    readonly property int count: Math.min(_effectiveCities.length, 4)

    property var _zoneOffsets: ({}) // tz -> { utcOffsetMin, valid }
    property var entries: []
    property real sweepAngle: 0
    property int _lastHour: -1
    property double _lastRefMs: 0

    readonly property bool reducedMotion: SettingsPreferences.accessibility.reduceMotion

    function _cityCode(c) {
        if (c.code && c.code.length > 0) return String(c.code).toUpperCase().slice(0, 3)
        const n = String(c.name || "").replace(/[^A-Za-z]/g, "")
        return n.length >= 3 ? n.slice(0, 3).toUpperCase() : (n.toUpperCase() || "UTC")
    }

    function _refreshZones() {
        const list = (cities && cities.length > 0) ? cities : defaultCities
        const tzs = list.slice(0, 4).map(c => c.tz || "UTC")
        const refDate = root.simulatedDate !== null ? root.simulatedDate : new Date()
        const refMs = refDate.getTime()
        // Reuse cached offsets shared across all city widgets (hourly TTL).
        const cached = ZoneCache.getAll(tzs)
        if (Object.keys(cached).length > 0) root._zoneOffsets = cached
        const missing = ZoneCache.getMissing(tzs, refMs)
        if (missing.length === 0) return
        if (zoneProc.running) return
        root._lastRefMs = refMs
        const py = "import json,sys,datetime,zoneinfo\n"
            + "ts=float(sys.argv[1])/1000.0\n"
            + "dt=datetime.datetime.fromtimestamp(ts, datetime.timezone.utc)\n"
            + "out={}\n"
            + "for z in json.loads(sys.argv[2]):\n"
            + "  try:\n"
            + "    off=dt.astimezone(zoneinfo.ZoneInfo(z)).utcoffset().total_seconds()/60.0\n"
            + "    out[z]={'utcOffsetMin':off,'valid':True}\n"
            + "  except Exception:\n"
            + "    out[z]={'utcOffsetMin':0,'valid':False}\n"
            + "print(json.dumps(out))\n"
        zoneProc.command = ["python3", "-c", py, String(refMs), JSON.stringify(missing)]
        zoneProc.running = true
    }

    Process {
        id: zoneProc
        stdout: StdioCollector {
            id: zOut
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(zOut.text.trim())
                    ZoneCache.putAll(parsed, root._lastRefMs)
                    const list = (cities && cities.length > 0) ? cities : defaultCities
                    root._zoneOffsets = ZoneCache.getAll(list.slice(0, 4).map(c => c.tz || "UTC"))
                } catch (e) {}
                root._update(root.simulatedDate !== null ? root.simulatedDate : new Date())
            }
        }
    }

    function _update(d) {
        const sec = root.reducedMotion ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
        root.sweepAngle = sec / 60 * 360

        const localUtcOffsetMin = -d.getTimezoneOffset()
        const localDayStart = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
        const utcMs = d.getTime()
        const out = []

        for (let i = 0; i < root.count; i++) {
            const c = root._effectiveCities[i]
            const tz = c.tz || "UTC"
            const info = root._zoneOffsets[tz]
            const cityOffsetMin = info ? info.utcOffsetMin : 0
            const diffMin = Math.round(cityOffsetMin - localUtcOffsetMin)
            const diffHr = diffMin / 60
            const absHr = Math.abs(diffHr)
            const hrStr = Number.isInteger(absHr) ? String(absHr) : absHr.toFixed(1)
            const offsetLabel = diffMin === 0 ? "+0HRS" : ((diffMin > 0 ? "+" : "-") + hrStr + "HRS")

            const cityDate = new Date(utcMs + cityOffsetMin * 60000)
            const cy = cityDate.getUTCFullYear()
            const cm = cityDate.getUTCMonth()
            const cd = cityDate.getUTCDate()
            const ch = cityDate.getUTCHours()
            const cmin = cityDate.getUTCMinutes()
            const csec = cityDate.getUTCSeconds()

            const cityDayStart = Date.UTC(cy, cm, cd)
            const dayDiff = Math.round((cityDayStart - localDayStart) / 86400000)
            const dayWord = dayDiff === 0 ? I18n.tr("Today")
                : dayDiff > 0 ? I18n.tr("Tomorrow") : I18n.tr("Yesterday")

            const minVal = cmin + csec / 60
            const hrVal = (ch % 12) + minVal / 60
            out.push({
                label: c.name || tz,
                code: root._cityCode(c),
                tz: tz,
                isDay: ch >= 6 && ch < 18,
                dayWord: dayWord,
                offsetLabel: offsetLabel,
                hourAngle: hrVal / 12 * 360,
                minuteAngle: minVal / 60 * 360,
                secondAngle: csec / 60 * 360
            })
        }
        root.entries = out
    }

    onSimulatedDateChanged: { root._refreshZones(); root._update(root.simulatedDate !== null ? root.simulatedDate : new Date()) }
    onCitiesChanged: { root._refreshZones(); root._update(root.simulatedDate !== null ? root.simulatedDate : new Date()) }
    onActiveChanged: if (root.active && root.simulatedDate === null) { root._update(new Date()) }
    Component.onCompleted: {
        root._refreshZones()
        root._update(root.simulatedDate !== null ? root.simulatedDate : new Date())
    }

    property int _lastSec: -1
    function _tick() {
        const d = new Date()
        const sec = root.reducedMotion ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
        root.sweepAngle = sec / 60 * 360
        if (d.getSeconds() !== root._lastSec) {
            root._lastSec = d.getSeconds()
            root._update(d)
            if (d.getHours() !== root._lastHour) {
                root._lastHour = d.getHours()
                root._refreshZones()
            }
        }
    }

    FrameAnimation {
        running: root.active && root.simulatedDate === null && root.needsSeconds && !root.reducedMotion
        onTriggered: root._tick()
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.simulatedDate === null && root.needsSeconds && root.reducedMotion
        onTriggered: root._tick()
    }
}
