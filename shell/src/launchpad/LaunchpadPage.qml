import QtQuick
import qs.file_drag
import Quickshell
import Quickshell.Io
import qs as PadUI
import qs.components
import qs.services
import qs.ui.topbar.statusarea.spotlight
import "../ui/topbar/statusarea/spotlight/SpotlightQuery.js" as Query
import "LaunchpadModel.js" as Model

// Pages of applications over the wallpaper, as in macOS up to Sequoia.
Item {
    id: page
    objectName: "launchpad"
    property int fadeMs: 240
    property real pixelRatio: 1
    readonly property var state: LaunchpadState
    enabled: state.opened

    // ---- What there is to show ----
    InstalledApplications { id: installed; onEntriesChanged: page.welcome() }
    readonly property var apps: installed.entries.slice().sort(Model.byName)
    readonly property var byId: {
        const map = {}
        for (const app of apps) map[app.id] = app
        return map
    }
    readonly property var appIds: apps.map(app => app.id)
    // An update of the list empties it for a moment, and an empty list is no news.
    function welcome() { Qt.callLater(() => { if (page.appIds.length) page.state.welcome(page.appIds) }) }

    // The order while something is dragged; it is kept only when it is dropped.
    property var draft: null
    readonly property var pages: draft ?? Model.shown(state.pages, appIds)
    onPagesChanged: {
        sync(tiles, [].concat(...pages).map(Model.keyOf))
        sync(inside, openFolder ? Model.folder(pages, openFolder)?.apps ?? [] : [])
    }
    readonly property var places: {
        const map = {}
        pages.forEach((row, number) => row.forEach((item, index) => { map[Model.keyOf(item)] = {page: number, index, item} }))
        return map
    }
    // Keep the tiles that stay, so that they can move to their new places.
    function sync(model, keys) {
        const wanted = new Set(keys), present = new Set()
        for (let i = model.count - 1; i >= 0; --i) {
            const key = model.get(i).key
            if (wanted.has(key)) present.add(key)
            else model.remove(i)
        }
        for (const key of keys) if (!present.has(key)) model.append({key})
    }
    function iconOf(id) { return byId[id] ? IconResolver.forApp(byId[id]) || IconResolver.generic() : "" }

    readonly property var m: Model.metrics(width, height, {
        bottom: dockEdge === "bottom" ? state.dockExtent : 0, left: dockEdge === "left" ? state.dockExtent : 0, right: dockEdge === "right" ? state.dockExtent : 0})
    readonly property var dock: ShellConfig.options.dockAppearance
    readonly property string dockEdge: dock.enable ? dock.position : ""

    readonly property string needle: field.text.trim()
    readonly property bool searching: needle !== ""
    readonly property var results: searching ? Model.search(apps, needle) : []
    onNeedleChanged: {
        found.reset(0)
        selected = searching ? results[0] ?? "" : ""
        if (searching) { closeFolder(); jiggles = false }
    }

    LaunchpadPager { id: grid; count: page.pages.length; width: page.width }
    LaunchpadPager { id: found; count: Math.max(1, Math.ceil(page.results.length / Model.capacity)); width: page.width }
    LaunchpadPager { id: folded; count: Math.max(1, Math.ceil(inside.count / Model.capacity)); width: page.panel.width }
    readonly property LaunchpadPager pager: searching ? found : openFolder ? folded : grid
    // The keys on the page in front.
    readonly property var listed: {
        if (!searching && !openFolder) return (pages[grid.page] ?? []).map(Model.keyOf)
        const list = searching ? results : Model.folder(pages, openFolder)?.apps ?? []
        return list.slice(pager.page * Model.capacity, (pager.page + 1) * Model.capacity)
    }

    // ---- Coming and going: one timeline that can turn back at any moment ----
    property bool entered: false
    FrameAnimation { running: !page.entered; onTriggered: { page.entered = true; raiseDock.restart() } }
    // The Dock comes above this window only after this window has been shown.
    Timer { id: raiseDock; interval: 50; onTriggered: if (page.state.opened) page.state.raiseDock = true }
    property real arrival: entered && state.opened ? 1 : 0
    Behavior on arrival { NumberAnimation { duration: page.fadeMs } }
    opacity: Math.pow(arrival, 1.5)

    Connections {
        target: page.state
        function onOpenedChanged() {
            if (!page.state.opened) { page.cancelDrag(); return }
            page.reset()
        }
    }
    function reset() {
        field.text = ""
        field.used = false
        openFolder = 0
        jiggles = false
        selected = ""
        doomed = ""
        grid.reset(0)
        field.input.forceActiveFocus()
    }
    Component.onCompleted: { welcome(); field.input.forceActiveFocus() }

    // ---- Folders ----
    property int openFolder: 0
    // The folder that is drawn, also while it closes.
    property int drawnFolder: 0
    property real unfold: openFolder ? 1 : 0
    Behavior on unfold { NumberAnimation { duration: ShellMotion.duration(250); easing.type: Easing.OutCubic } }
    onUnfoldChanged: if (unfold === 0 && !openFolder) { drawnFolder = 0; inside.clear() }
    Binding { target: page.state; property: "folderOpen"; value: page.openFolder > 0 && page.state.opened }
    function showFolder(number) {
        folded.reset(0)
        inside.clear()
        drawnFolder = number
        openFolder = number
        sync(inside, Model.folder(pages, number)?.apps ?? [])
        selected = ""
    }
    function closeFolder() {
        if (!openFolder) return
        endRename()
        openFolder = 0
        if (ShellMotion.motionScale === 0) { drawnFolder = 0; inside.clear() }
    }
    function endRename() {
        if (!title.activeFocus) return
        const name = title.text.trim()
        if (name && openFolder && name !== Model.folder(pages, openFolder)?.name) state.save(Model.rename(pages, openFolder, name))
        title.text = Qt.binding(() => Model.folder(page.pages, page.drawnFolder)?.name ?? "")
        field.input.forceActiveFocus()
    }
    readonly property var panel: Model.folderPanel(m, inside.count)
    readonly property point folderCentre: {
        const at = places["folder:" + drawnFolder]
        if (!at) return Qt.point(width / 2, height / 2)
        const spot = Model.place(m, at.index)
        return Qt.point(spot.x + (at.page - grid.page) * width, spot.y)
    }
    function blend(from, to) { return from + (to - from) * unfold }

    // ---- Selection, launching and removing ----
    property string selected: ""
    function select(dx, dy) {
        const next = Model.step(listed.indexOf(selected), listed.length, m.columns, dx, dy)
        if (next.page) turn(next.page, next.page < 0)
        else if (next.index >= 0) selected = listed[next.index]
    }
    function turn(direction, last) {
        const before = pager.page
        pager.go(before + direction)
        if (pager.page !== before) selected = listed[last ? listed.length - 1 : 0] ?? ""
    }
    function activate(key) {
        const number = places[key]?.item?.folder
        if (number) { showFolder(number); return }
        const app = byId[key]
        if (!app || jiggles) return
        app.execute()
        state.launched(key)
        state.close()
    }
    // One step back: out of the question, the wobbling, a folder, a search, and then out of Launchpad.
    function back() {
        if (dragged) cancelDrag()
        else if (doomed) doomed = ""
        else if (title.activeFocus) {
            title.text = Qt.binding(() => Model.folder(page.pages, page.drawnFolder)?.name ?? "")
            field.input.forceActiveFocus()
        }
        else if (jiggles) jiggles = false
        else if (openFolder) closeFolder()
        else if (field.text) field.text = ""
        else state.close()
    }

    property bool jiggles: false
    onJigglesChanged: {
        if (jiggles && !inventory.asked) { inventory.asked = true; inventory.running = true }
        if (jiggles) selected = ""
        else doomed = ""
    }
    // Only what the user installed can be deleted here: the same list and the same removal as in the Island.
    property var removable: ({})
    Process {
        id: inventory
        property bool asked: false
        command: [ShelfState.pythonExecutable, Quickshell.shellPath("island-shelf/backend.py"), "--application-job"]
        stdinEnabled: true
        onStarted: write('{"action":"applications"}\n')
        stdout: SplitParser {
            onRead: line => {
                try {
                    const map = {}
                    for (const row of JSON.parse(line).items || []) if (row.removable) map[row.kind === "flatpak" ? row.id : row.id.split("/").pop().replace(/\.desktop$/, "")] = row.id
                    page.removable = map
                } catch (_) {}
            }
        }
    }
    property string doomed: ""
    function remove(key) {
        if (removable[key]) ShelfState.send({action: "uninstall", id: removable[key], confirmed: true, removeData: false})
        doomed = ""
    }
    Timer { id: optionHeld; interval: 250; onTriggered: page.jiggles = true }

    // ---- Keyboard: the text always goes to the search field ----
    function key(event) {
        const paging = event.modifiers & (Qt.MetaModifier | Qt.ControlModifier)
        if (event.key === Qt.Key_Escape) back()
        else if (event.key === Qt.Key_Alt) { if (!searching && !event.isAutoRepeat) optionHeld.restart() }
        else if (doomed) { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) remove(doomed) }
        else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_Left && paging) turn(-1, false)
        else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Right && paging) turn(1, false)
        else if (event.key === Qt.Key_Left) select(-1, 0)
        else if (event.key === Qt.Key_Right) select(1, 0)
        else if (event.key === Qt.Key_Up) select(0, -1)
        else if (event.key === Qt.Key_Down) select(0, 1)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (selected) activate(selected) }
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {}
        else { optionHeld.stop(); return }
        event.accepted = true
    }
    function keyUp(event) {
        if (event.key !== Qt.Key_Alt || event.isAutoRepeat) return
        optionHeld.stop()
        if (!doomed) jiggles = false
    }

    PadUI.ControllerScope {
        scope: page
        area: "launchpad"
        active: page.state.opened && page.entered
        priority: 60
        autoSelect: false
        handler: code => {
            if (code === 0) { if (page.doomed) page.remove(page.doomed); else if (page.selected) page.activate(page.selected); else page.select(1, 0) }
            else if (code === 1) page.back()
            else if (code === 9) page.turn(-1, false)
            else if (code === 10) page.turn(1, false)
            else if (code === 11) page.select(0, -1)
            else if (code === 12) page.select(0, 1)
            else if (code === 13) page.select(-1, 0)
            else if (code === 14) page.select(1, 0)
            else return false
            return true
        }
        onDismissed: page.back()
    }

    LaunchpadBackdrop { anchors.fill: parent; output: page.state.output }

    // ---- Pointer: presses, long presses, swipes and drags over all the page ----
    property string dragged: ""
    property string goal: ""
    property point pointer
    property point grip
    property string intent: ""
    // Tiles glide to new places only when the user changes their order.
    property bool flows: false
    Timer { id: still; interval: 400; onTriggered: page.flows = false }

    function under(x, y) {
        if (searching) {
            for (let i = 0; i < listed.length; ++i) {
                const at = Model.resultPlace(m, i, results.length)
                if (Math.abs(x - at.x) <= m.icon / 2 && y >= at.y - m.icon / 2 && y <= at.y + m.icon / 2 + 20) return listed[i]
            }
            return ""
        }
        const spot = openFolder ? Model.hit(m, x, y, panel.x + 20, panel.y + 20, panel.rows) : Model.hit(m, x, y)
        return spot.item ? listed[spot.index] ?? "" : ""
    }
    function centre(key) {
        const index = listed.indexOf(key)
        return openFolder ? Model.folderPlace(m, panel, index) : Model.place(m, index)
    }
    function overPanel(x, y) { return x >= panel.x && x <= panel.x + panel.width && y >= panel.y && y <= panel.y + panel.height }

    function startDrag(key, x, y) {
        const at = centre(key)
        landing.stop()
        grip = Qt.point(x - at.x, y - at.y)
        pointer = Qt.point(x, y)
        ghost.x = at.x
        ghost.y = at.y
        ghost.key = key
        draft = pages
        dragged = key
        selected = ""
        flows = true
        still.stop()
    }
    Timer {
        id: toDesktop
        interval: 400
        onTriggered: {
            const key = page.dragged
            if (!page.byId[key]) return
            if (FileDragState.shortcut(key,"",page.iconOf(key))) {
                page.cancelDrag()
                Qt.callLater(() => page.state.close())
            }
        }
    }
    function dragTo(x, y) {
        if (byId[dragged] && y >= height - 40) {
            dwell.stop()
            intent = ""
            goal = ""
            pointer = Qt.point(x,y)
            ghost.x = x - grip.x
            ghost.y = y - grip.y
            if (!toDesktop.running) toDesktop.start()
            return
        }
        toDesktop.stop()
        pointer = Qt.point(x, y)
        ghost.x = x - grip.x
        ghost.y = y - grip.y
        let next = ""
        if (openFolder) {
            const spot = Model.hit(m, x, y, panel.x + 20, panel.y + 20, panel.rows)
            next = overPanel(x, y) ? "inside:" + (folded.page * Model.capacity + spot.index) : "leave"
        } else if (x < 40) next = grid.page > 0 ? "turn:-1" : ""
        else if (x > width - 40) next = grid.page < pages.length - 1 || pages[grid.page]?.some(item => Model.keyOf(item) !== dragged) ? "turn:1" : ""
        else {
            const spot = Model.hit(m, x, y), other = listed[spot.index] ?? ""
            if (other === dragged) next = ""
            else if (spot.icon && other && !dragged.startsWith("folder:")) next = "join:" + other
            else next = "move:" + spot.index
        }
        if (next === intent) return
        intent = next
        goal = ""
        dwell.stop()
        if (!next) return
        dwell.interval = next.startsWith("turn") ? 700 : next.startsWith("join") ? 120 : 250
        dwell.start()
    }
    Timer { id: dwell; onTriggered: page.follow() }
    function follow() {
        const [what, value] = [intent.slice(0, intent.indexOf(":")), intent.slice(intent.indexOf(":") + 1)]
        if (intent === "leave") {
            const spot = Model.hit(m, pointer.x, pointer.y)
            draft = Model.move(pages, dragged, grid.page, spot.index)
            closeFolder()
        } else if (what === "turn") {
            if (value === "1" && grid.page === pages.length - 1) draft = pages.concat([[]])
            grid.go(grid.page + Number(value))
            dwell.interval = 1000
            dwell.start()
            return
        } else if (what === "join") { goal = value; return }
        else if (what === "move") draft = Model.move(pages, dragged, grid.page, Number(value))
        else if (what === "inside") draft = Model.moveInFolder(pages, openFolder, dragged, Number(value))
        intent = ""
    }
    function drop() {
        toDesktop.stop()
        dwell.stop()
        let opens = 0
        if (intent.startsWith("join:")) {
            const target = intent.slice(5), fills = target.startsWith("folder:")
            const joined = Model.combine(pages, dragged, target, fills ? "" : folderName(target))
            draft = joined.pages
            if (!fills) opens = joined.folder
        } else if (intent.startsWith("move:") || intent.startsWith("inside:")) follow()
        const kept = Model.settle(pages), key = dragged
        intent = ""
        goal = ""
        dragged = ""
        state.save(kept)
        draft = null
        still.restart()
        land(key)
        if (opens) {
            showFolder(opens)
            title.forceActiveFocus()
            title.selectAll()
        }
    }
    function cancelDrag() {
        toDesktop.stop()
        if (!dragged) return
        dwell.stop()
        intent = ""
        goal = ""
        dragged = ""
        draft = null
        ghost.key = ""
        still.restart()
    }
    function land(key) {
        const index = listed.indexOf(key)
        if (index < 0 || ShellMotion.motionScale === 0) { ghost.key = ""; return }
        const at = centre(key)
        landing.toX = at.x
        landing.toY = at.y
        landing.start()
    }
    // macOS names a folder after the kind of its applications.
    function folderName(id) {
        const kind = byId[id] ? I18n.tr(Query.appCategory(byId[id])) : ""
        return kind && kind !== I18n.tr("Autres") ? kind : I18n.tr("Untitled")
    }

    MouseArea {
        id: touch
        objectName: "launchpad-touch"
        anchors.fill: parent
        property point origin
        property real lastX: 0
        property string target: ""
        property string mode: ""
        onPressed: mouse => {
            page.endRename()
            origin = Qt.point(mouse.x, mouse.y)
            lastX = mouse.x
            mode = ""
            target = page.doomed ? "" : page.under(mouse.x, mouse.y)
            if (page.doomed) { page.doomed = ""; mode = "done"; return }
            const badge = page.badgeUnder(mouse.x, mouse.y)
            if (badge) { page.doomed = badge; mode = "done"; return }
            if (target) longPress.restart()
        }
        onPositionChanged: mouse => {
            if (mode === "done") return
            if (!mode && Math.hypot(mouse.x - origin.x, mouse.y - origin.y) > 6) {
                longPress.stop()
                mode = target && !page.searching ? "drag" : "swipe"
                if (mode === "drag") page.startDrag(target, origin.x, origin.y)
            }
            if (mode === "drag" && page.dragged) page.dragTo(mouse.x, mouse.y)
            else if (mode === "swipe") page.pager.pull(mouse.x - lastX)
            lastX = mouse.x
        }
        onReleased: mouse => {
            longPress.stop()
            if (mode === "drag") { if (page.dragged) page.drop() }
            else if (mode === "swipe") page.pager.release()
            else if (!mode && target) page.activate(target)
            else if (!mode) {
                if (page.jiggles) page.jiggles = false
                else if (page.openFolder) { if (!page.overPanel(mouse.x, mouse.y)) page.closeFolder() }
                else page.state.close()
            }
            target = ""
        }
        onCanceled: { longPress.stop(); page.cancelDrag(); page.pager.release(); target = "" }
        Timer { id: longPress; interval: 700; onTriggered: { touch.mode = "done"; if (!page.searching) page.jiggles = true } }

        // A finger on a touchpad moves the page with it. A wheel turns whole pages.
        property real notches: 0
        Timer { id: lifted; interval: 90; onTriggered: page.pager.release() }
        Timer { id: turned; interval: 180; onTriggered: touch.notches = 0 }
        onWheel: wheel => {
            if (page.dragged || page.doomed) return
            const wheeled = wheel.pixelDelta.x === 0 && wheel.pixelDelta.y === 0
            if (!wheeled) {
                if (!page.pager.held && Math.abs(wheel.pixelDelta.x) <= Math.abs(wheel.pixelDelta.y)) return
                page.pager.pull(wheel.pixelDelta.x)
                lifted.restart()
                return
            }
            turned.restart()
            const before = notches
            notches += wheel.angleDelta.x || wheel.angleDelta.y
            if (Math.abs(before) < 120 && Math.abs(notches) >= 120) page.pager.go(page.pager.page - Math.sign(notches))
            else if (Math.abs(notches) >= 360) notches = 0
        }
    }
    function badgeUnder(x, y) {
        if (!jiggles) return ""
        const half = m.icon * .805 / 2
        return listed.find(key => {
            if (!removable[key]) return false
            const at = centre(key)
            return Math.hypot(x - at.x + half, y - at.y + half) <= 13
        }) ?? ""
    }

    // ---- Drawing ----
    ListModel { id: tiles }
    ListModel { id: inside }

    Item {
        id: desk
        anchors.fill: parent
        opacity: 1 - page.unfold
        visible: opacity > 0
        scale: (1.05 - .05 * page.arrival) * (1 - .07 * page.unfold)

        Item {
            x: -Math.round(grid.slide * page.width * page.pixelRatio) / page.pixelRatio
            visible: !page.searching
            Repeater {
                model: tiles
                LaunchpadTile {
                    id: cell
                    required property string key
                    objectName: "launchpad-tile-" + key
                    readonly property var spot: page.places[key] ?? null
                    readonly property var at: Model.place(page.m, spot?.index ?? 0)
                    readonly property bool near: !!spot && Math.abs(spot.page - grid.page) <= 1
                    property bool seen: near
                    onNearChanged: if (near) seen = true
                    metrics: page.m
                    pixelRatio: page.pixelRatio
                    x: Math.round(at.x) + (spot?.page ?? 0) * page.width
                    y: Math.round(at.y)
                    visible: !!spot && spot.page >= Math.floor(grid.slide) - (page.flows ? 1 : 0) && spot.page <= Math.ceil(grid.slide) + (page.flows ? 1 : 0)
                        && ghost.key !== key && !(page.drawnFolder && key === "folder:" + page.drawnFolder)
                    Behavior on x { enabled: page.flows; NumberAnimation { duration: ShellMotion.duration(300); easing.type: Easing.InOutQuad } }
                    Behavior on y { enabled: page.flows; NumberAnimation { duration: ShellMotion.duration(300); easing.type: Easing.InOutQuad } }
                    folder: Model.isFolder(spot?.item)
                    name: folder ? spot.item.name : page.byId[key]?.name ?? ""
                    icons: folder ? spot.item.apps.slice(0, 9).map(page.iconOf) : [page.iconOf(key)]
                    loaded: seen
                    fresh: page.state.fresh.includes(key)
                    held: touch.pressed && touch.target === key && touch.mode === ""
                    selected: page.selected === key
                    goal: page.goal === key
                    nameOpacity: goal ? 0 : 1
                    jiggles: page.jiggles
                    removable: !!page.removable[key]
                    Accessible.role: Accessible.Button
                    Accessible.name: name
                    Accessible.onPressAction: page.activate(key)
                    // The plate that forms under an application when another one is held over it.
                    Rectangle {
                        z: -1
                        visible: cell.goal && !cell.folder
                        width: cell.plate * 1.3
                        height: width
                        x: -width / 2
                        y: -height / 2
                        radius: width * .2
                        color: "#70ffffff"
                    }
                }
            }
        }
        Item {
            x: -found.slide * page.width
            visible: page.searching
            Repeater {
                model: page.results
                LaunchpadTile {
                    required property string modelData
                    required property int index
                    readonly property var at: Model.resultPlace(page.m, index % Model.capacity, page.results.length)
                    objectName: "launchpad-result-" + modelData
                    metrics: page.m
                    pixelRatio: page.pixelRatio
                    x: Math.round(at.x) + Math.floor(index / Model.capacity) * page.width
                    y: Math.round(at.y)
                    visible: index < (found.page + 2) * Model.capacity
                    name: page.byId[modelData]?.name ?? ""
                    icons: [page.iconOf(modelData)]
                    fresh: page.state.fresh.includes(modelData)
                    selected: page.selected === modelData
                    held: touch.pressed && touch.target === modelData && touch.mode === ""
                    Accessible.role: Accessible.Button
                    Accessible.name: name
                    Accessible.onPressAction: page.activate(modelData)
                }
            }
        }
        LaunchpadDots {
            objectName: "launchpad-dots"
            pager: grid
            visible: pager.count > 1 && !page.searching
            x: Math.round(page.m.centre - width / 2)
            y: Math.round(page.m.dots - height / 2)
        }
        LaunchpadField {
            id: field
            pixelRatio: page.pixelRatio
            x: Math.round(page.m.centre - width / 2)
            y: page.m.fieldTop
            input.Keys.onPressed: event => page.key(event)
            input.Keys.onReleased: event => page.keyUp(event)
        }
    }

    Item {
        id: folderView
        anchors.fill: parent
        visible: page.drawnFolder > 0
        scale: 1.05 - .05 * page.arrival

        Rectangle {
            id: panelPlate
            objectName: "launchpad-folder"
            readonly property real plate: page.m.icon * .805
            x: page.blend(page.folderCentre.x - plate / 2, page.panel.x)
            y: page.blend(page.folderCentre.y - plate / 2, page.panel.y)
            width: page.blend(plate, page.panel.width)
            height: page.blend(plate, page.panel.height)
            radius: page.blend(plate * .2, 34)
            color: "#70ffffff"
            clip: folded.count > 1
            Repeater {
                model: inside
                LaunchpadTile {
                    required property string key
                    required property int index
                    readonly property int order: page.openFolder ? Math.max(0, (Model.folder(page.pages, page.drawnFolder)?.apps ?? []).indexOf(key)) : index
                    readonly property var at: Model.folderPlace(page.m, page.panel, order % Model.capacity)
                    readonly property int mini: Math.min(8, order)
                    objectName: "launchpad-inside-" + key
                    metrics: page.m
                    pixelRatio: page.pixelRatio
                    property real restX: Math.round(at.x - page.panel.x)
                    property real restY: Math.round(at.y - page.panel.y)
                    Behavior on restX { enabled: page.flows; NumberAnimation { duration: ShellMotion.duration(300); easing.type: Easing.InOutQuad } }
                    Behavior on restY { enabled: page.flows; NumberAnimation { duration: ShellMotion.duration(300); easing.type: Easing.InOutQuad } }
                    x: page.blend(panelPlate.plate * (.22 + .28 * (mini % 3)), restX + (Math.floor(order / Model.capacity) - folded.slide) * page.panel.width)
                    y: page.blend(panelPlate.plate * (.22 + .28 * Math.floor(mini / 3)), restY)
                    opacity: order < 9 ? 1 : page.unfold
                    iconScale: page.blend(.215 * .805, 1)
                    nameOpacity: page.unfold
                    visible: ghost.key !== key
                    name: page.byId[key]?.name ?? ""
                    icons: [page.iconOf(key)]
                    fresh: page.state.fresh.includes(key)
                    held: touch.pressed && touch.target === key && touch.mode === ""
                    selected: page.selected === key
                    jiggles: page.jiggles
                    removable: !!page.removable[key]
                    Accessible.role: Accessible.Button
                    Accessible.name: name
                    Accessible.onPressAction: page.activate(key)
                }
            }
            LaunchpadDots {
                pager: folded
                opacity: page.unfold
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - 17 - height / 2
            }
        }
        TextInput {
            id: title
            objectName: "launchpad-folder-name"
            anchors.horizontalCenter: panelPlate.horizontalCenter
            y: page.panel.y - 32 - height / 2
            width: Math.min(contentWidth + 24, page.panel.width)
            horizontalAlignment: TextInput.AlignHCenter
            opacity: page.unfold
            text: Model.folder(page.pages, page.drawnFolder)?.name ?? ""
            maximumLength: 60
            selectByMouse: true
            color: "white"
            selectionColor: "#8096c8ff"
            selectedTextColor: "white"
            font.family: "SF Pro Display"
            font.pixelSize: 28
            font.weight: Font.Light
            renderType: TextRendering.at(page.pixelRatio)
            Accessible.role: Accessible.EditableText
            Accessible.name: I18n.tr("Folder name")
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) page.back()
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) page.endRename()
                else return
                event.accepted = true
            }
        }
    }

    // What is being dragged, above everything, and its way to its place once it is dropped.
    LaunchpadTile {
        id: ghost
        property string key: ""
        readonly property var item: key ? Model.find(page.pages, key)?.item ?? null : null
        objectName: "launchpad-ghost"
        visible: key !== ""
        metrics: page.m
        pixelRatio: page.pixelRatio
        folder: Model.isFolder(item)
        name: folder ? item.name : page.byId[key]?.name ?? ""
        icons: folder ? item.apps.slice(0, 9).map(page.iconOf) : key ? [page.iconOf(key)] : []
        held: page.dragged !== ""
        iconScale: page.dragged ? 1.13 : 1
        Behavior on iconScale { NumberAnimation { duration: ShellMotion.duration(160); easing.type: Easing.OutCubic } }
    }
    ParallelAnimation {
        id: landing
        property real toX: 0
        property real toY: 0
        NumberAnimation { target: ghost; property: "x"; to: landing.toX; duration: ShellMotion.duration(200); easing.type: Easing.OutCubic }
        NumberAnimation { target: ghost; property: "y"; to: landing.toY; duration: ShellMotion.duration(200); easing.type: Easing.OutCubic }
        onFinished: ghost.key = ""
    }

    Loader {
        id: question
        anchors.fill: parent
        active: page.doomed !== ""
        sourceComponent: LaunchpadDelete {
            readonly property var spot: page.centre(page.doomed)
            at: Qt.point(spot.x, spot.y)
            reach: page.m.icon / 2 + 12
            name: page.byId[page.doomed]?.name ?? ""
            icon: page.iconOf(page.doomed)
            pixelRatio: page.pixelRatio
            onCancelled: page.doomed = ""
            onConfirmed: page.remove(page.doomed)
        }
    }
}
