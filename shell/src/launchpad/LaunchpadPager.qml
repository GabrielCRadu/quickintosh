import QtQuick
import qs.services
import "LaunchpadModel.js" as Model

// Which page is shown, and how far the pages have slid on the way to it.
QtObject {
    id: pager
    property int count: 1
    property real width: 1
    property int page: 0
    property real slide: 0
    property bool held: false
    property real free: 0
    property real speed: 0
    property double movedAt: 0

    onCountChanged: if (page >= count) go(Math.max(0, count - 1))

    readonly property NumberAnimation motion: NumberAnimation {
        target: pager
        property: "slide"
        easing.type: Easing.OutQuart
    }
    function go(next) {
        held = false
        page = Math.max(0, Math.min(count - 1, next))
        motion.stop()
        motion.to = page
        motion.duration = ShellMotion.duration(500)
        if (motion.duration) motion.start()
        else slide = page
    }
    function reset(next) {
        motion.stop()
        held = false
        page = next
        slide = next
    }
    // Follow a finger or a pointer that moved by some points.
    function pull(distance) {
        const now = Date.now()
        if (!held) {
            motion.stop()
            held = true
            free = slide
            speed = 0
            movedAt = now - 16
        }
        free -= distance / width
        // In thousandths of a page each millisecond, smoothed over the last movements.
        speed = .6 * speed + .4 * (-distance / width * 1000 / Math.max(4, now - movedAt))
        movedAt = now
        slide = Model.pull(free, count)
    }
    function release() {
        if (!held) return
        if (Date.now() - movedAt > 120) speed = 0
        go(Model.rest(slide, page, speed, count))
    }
}
