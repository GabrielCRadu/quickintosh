.pragma library
// SPDX-License-Identifier: GPL-3.0-only
// Shared screen-wide Dual Kawase (iters=1) blur cache for Quickintosh lg_* widgets.
// Keyed by (coordRoot, wallpaperItem, mirrorBackdropY, shaderDir); ref-counted so
// entries are destroyed automatically when the last widget detaches.

var _entries = []
var _comp = null

function _ensureComponent() {
    if (_comp) return _comp
    _comp = Qt.createComponent("LgSharedBlur.qml")
    return _comp
}

function acquire(coordRoot, wallpaperItem, mirrorBackdropY, shaderDir, sourceW, sourceH) {
    if (!coordRoot || !wallpaperItem || sourceW <= 0 || sourceH <= 0) return null
    for (var i = 0; i < _entries.length; i++) {
        var e = _entries[i]
        if (e.root === coordRoot && e.wp === wallpaperItem
                && e.mirror === !!mirrorBackdropY && e.shaderDir === shaderDir) {
            e.refs += 1
            e.item.sourceW = sourceW
            e.item.sourceH = sourceH
            return e
        }
    }
    var comp = _ensureComponent()
    if (!comp || comp.status !== 1) return null
    var item = comp.createObject(coordRoot, {
        wallpaperItem: wallpaperItem,
        mirrorBackdropY: !!mirrorBackdropY,
        shaderDir: shaderDir,
        sourceW: sourceW,
        sourceH: sourceH
    })
    if (!item) return null
    var entry = {
        root: coordRoot,
        wp: wallpaperItem,
        mirror: !!mirrorBackdropY,
        shaderDir: shaderDir,
        item: item,
        refs: 1
    }
    _entries.push(entry)
    return entry
}

function release(entry, ownerId) {
    if (!entry) return
    if (entry.item && ownerId !== undefined) {
        try { entry.item.removeConsumer(ownerId) } catch (err) {}
    }
    entry.refs -= 1
    if (entry.refs <= 0) {
        var idx = _entries.indexOf(entry)
        if (idx >= 0) _entries.splice(idx, 1)
        if (entry.item) {
            try { entry.item.destroy() } catch (err) {}
        }
    }
}
