// Only request the actual payload at drop time. Wayland sources may defer it.
function parse(drop) {
    const formats = drop.formats
    const data = type => formats.includes(type) ? drop.getDataAsString(type) : ""
    function mozilla(type) {
        if (!formats.includes(type)) return ""
        // Gecko may supply the name and URL as native UTF-16.
        const bytes = new Uint8Array(drop.getDataAsArrayBuffer(type))
        if (bytes.length > 65536) return ""
        if (bytes.length >= 2 && bytes.length % 2 === 0 && bytes[1] === 0) {
            let result = ""
            for (const unit of new Uint16Array(bytes.buffer)) result += String.fromCharCode(unit)
            return result.replace(/\0+$/, "")
        }
        return data(type)
    }
    const app = data("application/x-quickintosh-app")
    if (app) return {kind:"app-shortcut", values:[app]}
    let values = drop.hasUrls ? Array.from(drop.urls, String) : []
    if (values.length && values.every(url => /^file:\/\//i.test(url)))
        return {kind:"transfer", values}
    const moz = (mozilla("text/x-moz-url") || mozilla("text/x-moz-url-data")).replace(/\0/g, "").split(/\r?\n/)
    if (!values.length) {
        const text = moz[0] || (drop.hasText ? drop.text : "")
        values = text.trim().split(/\r?\n/)
    }
    if (!values.every(url => /^https?:\/\/[^\s/]+/i.test(url) && !/\s/.test(url))) return null
    return {kind:"web-shortcut", values, name:values.length === 1 ? moz[1] || mozilla("text/x-moz-url-desc") : ""}
}
