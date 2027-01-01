// The full-screen Launchpad without its drawing: where things go, what is on each page, what a search finds.
//
// A layout is a list of pages, a page a list of places. A place is the id of an application,
// or a folder: {folder: its number, name, apps: [ids]}. Every function returns a new layout.

const capacity = 35
const landscape = {columns: 7, rows: 5}
const portrait = {columns: 5, rows: 7}

// The spacing of Launchpad in macOS, measured on screens from 1280x720 to 2560x1440: five rows share the
// space between the search field and the page dots, and an icon leaves 50 points of its row to its name.
// The narrowest columns are 1.765 icons wide.
function metrics(width, height, insets) {
    const grid = height > width ? portrait : landscape
    const top = insets?.top || 0, left = insets?.left || 0, right = insets?.right || 0
    const fieldTop = top + 25, fieldBottom = fieldTop + 25
    const dots = height - (insets?.bottom || 0) - 46
    const row = Math.max(48, (dots - fieldBottom) / (grid.rows + .31))
    const room = Math.max(48, (width - left - right - 180) / grid.columns)
    const icon = Math.round(Math.max(24, Math.min(row - 50, 141, room / 1.7)))
    const column = Math.min(room, Math.max(173, 1.765 * icon))
    return {columns: grid.columns, rows: grid.rows, column, row, icon, fieldTop, dots, width, height,
        centre: left + (width - left - right) / 2, left: left + (width - left - right - grid.columns * column) / 2, top: fieldBottom}
}

// Centre of the icon in a place, from the left edge of its page.
function place(m, index) {
    return {x: m.left + (index % m.columns + .5) * m.column, y: m.top + (Math.floor(index / m.columns) + .5) * m.row}
}

// A single row of results is centred.
function resultPlace(m, index, count) {
    const at = place(m, index)
    return count < m.columns ? {x: at.x + (m.columns - count) * m.column / 2, y: at.y} : at
}

// The panel of an open folder keeps the columns and rows of the page. Its name stands in the 64 points above it.
function folderPanel(m, count) {
    const rows = Math.max(1, Math.min(m.rows, Math.ceil(count / m.columns)))
    const width = m.columns * m.column + 40, height = rows * m.row + 65
    return {x: m.centre - width / 2, y: Math.max(Math.min(64, m.height - height - 4), (m.height - height) / 2), width, height, rows}
}
function folderPlace(m, panel, index) {
    return {x: panel.x + 20 + (index % m.columns + .5) * m.column,
        y: panel.y + 20 + (Math.floor(index / m.columns) + .5) * m.row}
}

// What is under a point: a place of the grid, and whether it is on the icon or beside it.
function hit(m, x, y, originX, originY, rows) {
    const left = originX ?? m.left, top = originY ?? m.top
    const column = Math.floor((x - left) / m.column), row = Math.floor((y - top) / m.row)
    const inside = column >= 0 && column < m.columns && row >= 0 && row < (rows || m.rows)
    const dx = x - left - (column + .5) * m.column, dy = y - top - (row + .5) * m.row
    const c = Math.max(0, Math.min(m.columns - 1, column)), r = Math.max(0, Math.min((rows || m.rows) - 1, row))
    return {index: r * m.columns + c, inside, after: dx > 0, icon: inside && Math.abs(dx) <= m.icon * .5 && Math.abs(dy) <= m.icon * .5,
        item: inside && Math.abs(dx) <= m.icon * .5 && dy >= -m.icon * .5 && dy <= m.icon * .5 + 20}
}

function isFolder(item) { return !!item && typeof item === "object" }
function keyOf(item) { return isFolder(item) ? "folder:" + item.folder : item }
function copy(pages) {
    return pages.map(page => page.map(item => isFolder(item) ? Object.assign({}, item, {apps: item.apps.slice()}) : item))
}

// A full page gives its last places to the next one. Pages without anything go away.
function settle(pages) {
    const out = copy(pages)
    for (let i = 0; i < out.length; ++i) {
        out[i] = out[i].filter(item => !isFolder(item) || item.apps.length)
        if (out[i].length <= capacity) continue
        const rest = out[i].splice(capacity)
        if (i + 1 < out.length) out[i + 1] = rest.concat(out[i + 1])
        else out.push(rest)
    }
    return out.filter(page => page.length)
}

// A file can be edited by hand or be damaged: keep only what is a layout, and each application once.
function read(text) {
    let data = null
    try { data = JSON.parse(text) } catch (_) {}
    const seen = {}, numbers = {}
    let next = 1
    const unique = id => typeof id === "string" && id && !seen[id] && (seen[id] = true)
    const pages = (Array.isArray(data?.pages) ? data.pages : []).map(page => (Array.isArray(page) ? page : []).map(item => {
        if (!isFolder(item)) return unique(item) ? item : null
        const apps = (Array.isArray(item.apps) ? item.apps : []).filter(unique)
        if (!apps.length) return null
        let number = Number.isSafeInteger(item.folder) && item.folder > 0 && !numbers[item.folder] ? item.folder : 0
        while (!number) { if (!numbers[next]) number = next; ++next }
        numbers[number] = true
        return {folder: number, name: typeof item.name === "string" ? item.name : "", apps}
    }).filter(Boolean))
    return {pages: settle(pages), fresh: (Array.isArray(data?.fresh) ? data.fresh : []).filter(id => seen[id])}
}
function write(pages, fresh) { return JSON.stringify({version: 1, pages, fresh}, null, 1) + "\n" }

function ids(pages) {
    const out = []
    for (const page of pages) for (const item of page) isFolder(item) ? out.push(...item.apps) : out.push(item)
    return out
}

// Applications that the layout does not have yet go after the last one, in the order they are given.
function add(pages, apps) {
    const known = new Set(ids(pages)), fresh = apps.filter(id => !known.has(id))
    if (!fresh.length) return {pages, fresh}
    const out = copy(pages)
    for (const id of fresh) {
        if (!out.length || out[out.length - 1].length >= capacity) out.push([])
        out[out.length - 1].push(id)
    }
    return {pages: out, fresh}
}

// Only what is installed. The saved layout keeps the place of an application that is away for a moment.
function shown(pages, apps) {
    const has = new Set(apps)
    return settle(pages.map(page => page.filter(item => isFolder(item) || has.has(item))
        .map(item => isFolder(item) ? Object.assign({}, item, {apps: item.apps.filter(id => has.has(id))}) : item)))
}

function find(pages, key) {
    for (let page = 0; page < pages.length; ++page) for (let index = 0; index < pages[page].length; ++index) {
        const item = pages[page][index]
        if (keyOf(item) === key) return {page, index, item, folder: null}
        if (isFolder(item) && item.apps.includes(key)) return {page, index: item.apps.indexOf(key), item: key, folder: item.folder}
    }
    return null
}
function folder(pages, number) { return find(pages, "folder:" + number)?.item || null }

// Empty pages stay while something is dragged: settle() removes them when it is dropped.
function take(pages, key) {
    const out = copy(pages), at = find(out, key)
    if (!at) return {pages: out, item: null}
    if (at.folder !== null) folder(out, at.folder).apps.splice(at.index, 1)
    else out[at.page].splice(at.index, 1)
    return {pages: out, item: at.item}
}
function move(pages, key, page, index) {
    const taken = take(pages, key)
    if (!taken.item) return pages
    const out = taken.pages
    while (out.length <= page) out.push([])
    out[page].splice(Math.max(0, Math.min(index, out[page].length)), 0, taken.item)
    for (let i = page; i < out.length && out[i].length > capacity; ++i) {
        if (i + 1 === out.length) out.push([])
        out[i + 1].unshift(out[i].pop())
    }
    return out
}
function moveInFolder(pages, number, key, index) {
    const at = find(pages, key)
    if (at?.folder !== number) return pages
    const taken = take(pages, key), apps = folder(taken.pages, number).apps
    apps.splice(Math.max(0, Math.min(index, apps.length)), 0, key)
    return taken.pages
}
// An application dropped on another makes a folder of both; on a folder it goes into it.
function combine(pages, key, target, name) {
    const source = find(pages, key), goal = find(pages, target)
    if (!source || isFolder(source.item) || !goal || goal.folder !== null || key === target) return {pages, folder: 0}
    const taken = take(pages, key), at = find(taken.pages, target)
    if (isFolder(at.item)) {
        at.item.apps.push(key)
        return {pages: taken.pages, folder: at.item.folder}
    }
    let number = 1
    for (const page of pages) for (const item of page) if (isFolder(item)) number = Math.max(number, item.folder + 1)
    taken.pages[at.page][at.index] = {folder: number, name, apps: [target, key]}
    return {pages: taken.pages, folder: number}
}
function rename(pages, number, name) {
    const out = copy(pages), item = folder(out, number)
    if (item) item.name = name
    return out
}

// The order of a list of names, the same whatever the locale does with capitals.
function byName(a, b) {
    const one = plain(a.name), other = plain(b.name)
    return one < other ? -1 : one > other ? 1 : a.id < b.id ? -1 : 1
}
function bare(text) { return String(text || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
function plain(text) { return bare(text).toLowerCase() }

function wordPart(c) { return !!c && (c.toLowerCase() !== c.toUpperCase() || c >= "0" && c <= "9") }
// Words begin after a space or a sign, and at a capital: "GarageBand" has two.
function wordStart(name, i) { return wordPart(name[i]) && (!wordPart(name[i - 1]) || name[i] !== name[i].toLowerCase()) }

// As in macOS, the text is the start of a word of the name or its initials. Names that start with it come first.
// Only when there is none of these is it looked for inside the words.
function search(apps, text) {
    const needle = plain(text).trim()
    if (!needle) return []
    const rank = app => {
        const name = bare(app.name), low = name.toLowerCase(), at = low.indexOf(needle)
        if (at === 0) return 0
        for (let i = at; i > 0; i = low.indexOf(needle, i + 1)) if (wordStart(name, i)) return 1
        let initials = ""
        for (let i = 0; i < name.length; ++i) if (wordStart(name, i)) initials += low[i]
        if (needle.length > 1 && initials.startsWith(needle)) return 2
        return at > 0 ? 3 : 4
    }
    const rows = apps.map(app => ({app, rank: rank(app)})), good = rows.filter(row => row.rank < 3)
    return (good.length ? good : rows.filter(row => row.rank === 3))
        .sort((a, b) => a.rank - b.rank || byName(a.app, b.app)).map(row => row.app.id)
}

// The next selection for an arrow key, or a page to turn to when it leaves this one.
function step(index, count, columns, dx, dy) {
    if (!count) return {index: -1, page: dx}
    if (index < 0) return {index: 0, page: 0}
    if (dy) {
        const row = Math.floor(index / columns) + dy, last = Math.floor((count - 1) / columns)
        return {index: row < 0 || row > last ? index : Math.min(count - 1, index + dy * columns), page: 0}
    }
    const next = index + dx
    return next < 0 || next >= count ? {index, page: dx} : {index: next, page: 0}
}

// Where a page comes to rest after a swipe: a short, quick one turns it as a long one does.
function rest(slide, page, speed, pages) {
    const moved = slide - page
    const turn = Math.abs(moved) > .5 || Math.abs(moved) > .06 && moved * speed > 0 && Math.abs(speed) > .4 ? Math.sign(moved) : 0
    return Math.max(0, Math.min(pages - 1, page + turn))
}
// Beyond the first and the last page there is less and less to pull.
function pull(slide, pages) {
    const over = slide < 0 ? slide : slide > pages - 1 ? slide - pages + 1 : 0
    return over ? slide - over + over / (1 + 3 * Math.abs(over)) : slide
}
