pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: cache
    visible: false
    readonly property var active: new Map()

    function acquire(key, card) {
        let entry = active.get(key)
        if (!entry) {
            // The engine owns the sampler. Only its visual parent needs a window.
            entry = sampler.createObject(cache, {source: key, parent: card})
            active.set(key, entry)
        }
        entry.cards.add(card)
        return entry
    }

    function release(entry, card) {
        entry.cards.delete(card)
        if (entry.cards.size) {
            if (entry.parent === card) entry.parent = Array.from(entry.cards)[0]
            return
        }
        active.delete(entry.source)
        entry.stop()
        entry.destroy()
    }

    // Preserve the chroma weighting of the MacShell palette.
    function average(pixels) {
        let red = 0, green = 0, blue = 0, sum = 0
        for (let i = 0; i < pixels.length; i += 4) {
            const r = pixels[i] / 255, g = pixels[i + 1] / 255, b = pixels[i + 2] / 255
            const spread = Math.max(r, g, b) - Math.min(r, g, b)
            const weight = 0.05 + 4 * spread * spread
            red += r * weight
            green += g * weight
            blue += b * weight
            sum += weight
        }
        return Qt.rgba(red / sum, green / sum, blue / sum, 1)
    }

    readonly property Component sampler: Component {
        Canvas {
            id: reader
            required property string source
            readonly property var cards: new Set()
            property color sample: "transparent"
            property int attempts: 0
            property bool stopped: false
            visible: false
            width: 16
            height: 16

            function stop() {
                stopped = true
                retry.stop()
                unloadImage(source)
            }

            function read() {
                if (stopped) return
                if (isImageLoaded(source)) {
                    retry.stop()
                    requestPaint()
                } else {
                    if (attempts) unloadImage(source)
                    if (++attempts < 9) retry.restart()
                    loadImage(source)
                }
            }

            Timer {
                id: retry
                interval: 600
                onTriggered: reader.read()
            }
            Component.onCompleted: read()
            onImageLoaded: if (!stopped && isImageLoaded(source)) read()
            onPaint: {
                if (stopped || !isImageLoaded(source)) return
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.drawImage(source, 0, 0, width, height)
                sample = cache.average(ctx.getImageData(0, 0, width, height).data)
                stop()
            }
        }
    }
}
