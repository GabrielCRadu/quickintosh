.pragma library

// Which of several players the desktop shows and controls: as on macOS, the one that
// started playing last. `recent` lists the players by when they were last heard.

// playerctld repeats another player under a second name.
function distinct(players) {
    return players.filter(player => player && !/\.playerctld$/.test(player.dbusName || ""))
}

function first(player, recent, players) {
    return [player].concat(recent.filter(other => other !== player && players.includes(other)))
}

// A player started or stopped. One that stops while another plays gives up its place.
function changed(player, recent, players) {
    if (player.isPlaying || !players.some(other => other.isPlaying)) return first(player, recent, players)
    return recent.filter(other => players.includes(other))
}

// A player picked by hand stays until another one starts while it is silent.
function keepsChoice(chosen, started) {
    return !!chosen && (chosen === started || chosen.isPlaying)
}

function active(players, recent, chosen) {
    if (chosen && players.includes(chosen)) return chosen
    const known = recent.filter(player => players.includes(player))
    return known.find(player => player.isPlaying) || players.find(player => player.isPlaying)
        || known[0] || players[0] || null
}

// Live radio has no end: browsers report none, or days to centuries.
function knownLength(seconds, supported) {
    return supported && seconds > 0 && seconds < 2 * 24 * 3600 ? seconds : 0
}
