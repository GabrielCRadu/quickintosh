.pragma library
// SPDX-License-Identifier: GPL-3.0-only
// Shared hourly IANA zoneinfo offset cache for Quickintosh LgWorldClock instances.
// Prevents N city widgets from each spawning python3 every minute; offsets only
// change on DST transitions, so caching for 1 hour (or until >2 min clock jump /
// simulatedDate shift) cuts subprocess forks from ~180/hour to ~1/hour.

var TTL_MS = 60 * 60 * 1000
var _entries = {} // tz -> { utcOffsetMin, valid, refMs, fetchedWallMs }
var _lastWallMs = 0

function getMissing(tzs, refMs) {
    var now = Date.now()
    // Detect suspend/resume or NTP jump (> 2 min wall jump backwards or > 1 hr forward)
    if (_lastWallMs > 0 && (now < _lastWallMs - 120000 || now > _lastWallMs + TTL_MS)) {
        _entries = {}
    }
    _lastWallMs = now
    var missing = []
    var seen = {}
    for (var i = 0; i < tzs.length; i++) {
        var z = tzs[i] || "UTC"
        if (seen[z]) continue
        seen[z] = true
        var e = _entries[z]
        if (!e || Math.abs(refMs - e.refMs) > TTL_MS || Math.abs(now - e.fetchedWallMs) > TTL_MS) {
            missing.push(z)
        }
    }
    return missing
}

function getAll(tzs) {
    var out = {}
    for (var i = 0; i < tzs.length; i++) {
        var z = tzs[i] || "UTC"
        if (_entries[z]) out[z] = { utcOffsetMin: _entries[z].utcOffsetMin, valid: _entries[z].valid }
    }
    return out
}

function putAll(parsed, refMs) {
    var now = Date.now()
    _lastWallMs = now
    for (var z in parsed) {
        if (!parsed.hasOwnProperty(z)) continue
        var v = parsed[z]
        _entries[z] = {
            utcOffsetMin: v.utcOffsetMin,
            valid: !!v.valid,
            refMs: refMs,
            fetchedWallMs: now
        }
    }
}
