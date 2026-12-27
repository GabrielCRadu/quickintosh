// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/WorldClock.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Uses JS Intl.DateTimeFormat timezone resolution (zero subprocesses, live DST support).

import QtQuick
import qs.services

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

    property var entries: []
    property real sweepAngle: 0

    readonly property bool reducedMotion: SettingsPreferences.accessibility.reduceMotion

    function _cityCode(c) {
        if (c.code && c.code.length > 0) return String(c.code).toUpperCase().slice(0, 3)
        const n = String(c.name || "").replace(/[^A-Za-z]/g, "")
        return n.length >= 3 ? n.slice(0, 3).toUpperCase() : (n.toUpperCase() || "UTC")
    }

    function _localParts(date, tz) {
        try {
            const fmt = new Intl.DateTimeFormat("en-US", {
                timeZone: tz,
                year: "numeric", month: "numeric", day: "numeric",
                hour: "numeric", minute: "numeric", second: "numeric",
                hour12: false
            })
            const map = {}
            for (const p of fmt.formatToParts(date)) map[p.type] = parseInt(p.value, 10)
            const h = (map.hour === 24) ? 0 : (map.hour || 0)
            return { y: map.year, m: map.month, d: map.day, h: h, min: map.minute || 0, s: map.second || 0 }
        } catch (e) {
            return { y: date.getUTCFullYear(), m: date.getUTCMonth() + 1, d: date.getUTCDate(),
                     h: date.getUTCHours(), min: date.getUTCMinutes(), s: date.getUTCSeconds() }
        }
    }

    function _update(d) {
        const sec = root.reducedMotion ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
        root.sweepAngle = sec / 60 * 360

        const localYMD = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        const localUtcMs = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate(), d.getHours(), d.getMinutes())
        const out = []
        for (let i = 0; i < root.count; i++) {
            const c = root._effectiveCities[i]
            const lp = root._localParts(d, c.tz || "UTC")
            const cityUtcMs = Date.UTC(lp.y, lp.m - 1, lp.d, lp.h, lp.min)
            const diffMin = Math.round((cityUtcMs - localUtcMs) / 60000)
            const diffHr = diffMin / 60
            const absHr = Math.abs(diffHr)
            const hrStr = Number.isInteger(absHr) ? String(absHr) : absHr.toFixed(1)
            const offsetLabel = diffMin === 0 ? "+0HRS" : ((diffMin > 0 ? "+" : "-") + hrStr + "HRS")
            const cityDayMs = new Date(lp.y, lp.m - 1, lp.d).getTime()
            const dayDiff = Math.round((cityDayMs - localYMD) / 86400000)
            const dayWord = dayDiff === 0 ? I18n.tr("Today")
                : dayDiff > 0 ? I18n.tr("Tomorrow") : I18n.tr("Yesterday")
            const sAngle = lp.s / 60 * 360
            const minVal = lp.min + lp.s / 60
            const hrVal = (lp.h % 12) + minVal / 60
            out.push({
                label: c.name || c.tz || "City",
                code: root._cityCode(c),
                tz: c.tz || "UTC",
                isDay: lp.h >= 6 && lp.h < 18,
                dayWord: dayWord,
                offsetLabel: offsetLabel,
                hourAngle: hrVal / 12 * 360,
                minuteAngle: minVal / 60 * 360,
                secondAngle: sAngle
            })
        }
        root.entries = out
    }

    property int _lastSec: -1
    onSimulatedDateChanged: root._update(root.simulatedDate !== null ? root.simulatedDate : new Date())
    onCitiesChanged: root._update(root.simulatedDate !== null ? root.simulatedDate : new Date())

    Timer {
        interval: root.reducedMotion ? 1000 : 16
        repeat: true
        running: root.active && root.simulatedDate === null && root.needsSeconds
        onTriggered: {
            const d = new Date()
            const sec = root.reducedMotion ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
            root.sweepAngle = sec / 60 * 360
            if (d.getSeconds() !== root._lastSec) {
                root._lastSec = d.getSeconds()
                root._update(d)
            }
        }
        Component.onCompleted: root._update(root.simulatedDate !== null ? root.simulatedDate : new Date())
    }
}
