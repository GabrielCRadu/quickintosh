pragma Singleton
import QtQuick
import Quickshell

// Which glyphs a text uses. Native ones are the crispest at whole display scales. At
// fractional ones (1.2x) their cache can draw wrong letters, so text uses the
// scale-independent ones there.
Singleton {
    // On some computers the letters go wrong at 100% too (#14). There QUICKINTOSH_SAFE_TEXT=1
    // chooses the scale-independent glyphs always, a little thinner at small sizes.
    readonly property bool safe: Quickshell.env("QUICKINTOSH_SAFE_TEXT") === "1"

    function at(ratio) {
        return !safe && Math.abs(ratio - Math.round(ratio)) < 0.01 ? Text.NativeRendering : Text.QtRendering
    }
}
