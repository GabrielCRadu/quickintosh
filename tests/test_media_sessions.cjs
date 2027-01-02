// Which of several players the desktop shows and its media keys control.
const assert = require('node:assert/strict')
const fs = require('node:fs'), vm = require('node:vm')
const source = fs.readFileSync('shell/src/services/MediaSessions.js', 'utf8').replace(/^\.pragma library\s*/, '')
const s = {}
vm.createContext(s)
vm.runInContext(source, s)

const player = name => ({dbusName: 'org.mpris.MediaPlayer2.' + name, isPlaying: false})
const music = player('music'), browser = player('firefox.instance_1_5'), video = player('mpv')
const players = [music, browser, video]
let recent = [], chosen = null
function set(target, playing) {
    target.isPlaying = playing
    if (playing && !s.keepsChoice(chosen, target)) chosen = null
    recent = s.changed(target, recent, players)
}
const active = () => s.active(players, recent, chosen)

assert.equal(s.active([], [], null), null)
assert.equal(active(), music, 'nothing was heard yet: the first')

// The report: an idle player is listed first and the browser plays.
set(browser, true)
assert.equal(active(), browser)
set(browser, false)
assert.equal(active(), browser, 'a paused browser keeps the keys, so that Play resumes it')

// The last one that started, then back to the one that still plays.
set(music, true); set(video, true)
assert.equal(active(), video)
set(video, false)
assert.equal(active(), music)
set(music, false)
assert.equal(active(), music, 'the last one heard, not the last one started')

// A choice by hand stays while it plays, and while nothing else starts.
chosen = browser
assert.equal(active(), browser)
set(browser, true); set(video, true)
assert.equal(active(), browser)
set(browser, false)
assert.equal(active(), browser)
set(video, false); set(video, true)
assert.equal(active(), video, 'another one started while the chosen one was silent')

// Players leave.
assert.equal(s.active([music, browser], recent, chosen), browser, 'the next one heard')
assert.equal(s.active([music], recent, video), music)
assert.ok(!s.changed(music, [video, browser], [music, browser]).includes(video), 'and are forgotten')

// playerctld repeats another player.
assert.deepEqual([...s.distinct([player('playerctld'), music, null])], [music])

// Live radio: Firefox and Chromium report no length, days or centuries.
assert.equal(s.knownLength(203, true), 203)
for (const [seconds, supported] of [[6.9, false], [268435, true], [9223372036854.775, true], [-1, true], [NaN, true]])
    assert.equal(s.knownLength(seconds, supported), 0)
console.log('PASS the last player heard, choices by hand, players that leave and live radio')
