.pragma library

var DEFAULT_ITEM_ORDER = [
    "display",
    "volume",
    "ethernet",
    "notifications",
    "spotlight",
    "controlCenter",
    "ai",
    "bluetooth",
    "wifi",
    "battery",
    "clock"
];

var ITEM_META = {
    display: { label: "Display", toggle: "brightnessVisible", defaultVisible: false },
    volume: { label: "Sound", toggle: "volumeVisible", defaultVisible: true },
    ethernet: { label: "Ethernet", toggle: "showEthernet", defaultVisible: true },
    notifications: { label: "Notifications", toggle: "showNotifications", defaultVisible: true },
    spotlight: { label: "Spotlight", toggle: "showSpotlight", defaultVisible: true },
    controlCenter: { label: "Control Center", toggle: "showControlCenter", defaultVisible: true },
    ai: { label: "AI", toggle: "showAI", defaultVisible: true },
    bluetooth: { label: "Bluetooth", toggle: "showBluetooth", defaultVisible: true },
    wifi: { label: "Wi-Fi", toggle: "showWifi", defaultVisible: true },
    battery: { label: "Battery", toggle: "batteryVisible", defaultVisible: true },
    clock: { label: "Clock", toggle: "clockVisible", defaultVisible: true }
};

function defaultOrder() {
    return DEFAULT_ITEM_ORDER.slice();
}

function normalizeOrder(saved) {
    var known = {};
    var i;
    for (i = 0; i < DEFAULT_ITEM_ORDER.length; i++) known[DEFAULT_ITEM_ORDER[i]] = true;
    var result = [];
    var seen = {};
    if (saved && saved.length) {
        for (i = 0; i < saved.length; i++) {
            var id = String(saved[i] || "");
            if (id && known[id] && !seen[id]) {
                seen[id] = true;
                result.push(id);
            }
        }
    }
    for (i = 0; i < DEFAULT_ITEM_ORDER.length; i++) {
        var fallback = DEFAULT_ITEM_ORDER[i];
        if (!seen[fallback]) {
            seen[fallback] = true;
            result.push(fallback);
        }
    }
    return result;
}

function moveItem(order, id, delta) {
    var list = normalizeOrder(order);
    var idx = list.indexOf(id);
    if (idx < 0) return list;
    var target = idx + delta;
    if (target < 0 || target >= list.length) return list;
    var moved = list.splice(idx, 1)[0];
    list.splice(target, 0, moved);
    return list;
}

function labelFor(id) {
    return ITEM_META[id] ? ITEM_META[id].label : id;
}

function toggleKeyFor(id) {
    return ITEM_META[id] ? ITEM_META[id].toggle : "";
}

function defaultVisibleFor(id) {
    return ITEM_META[id] ? ITEM_META[id].defaultVisible : true;
}

function indexOfItem(order, id) {
    var list = normalizeOrder(order);
    var idx = list.indexOf(id);
    return idx >= 0 ? idx : list.length;
}
