// On-watch settings menu for the watch face.
//
// Opened from the watch face by tap (FaceTapDelegate) or from the system
// settings editor via AppBase.getSettingsView(). Menu2-based: the top level
// lists the five complication slots, the second time zone offset and the
// stealth theme; each item opens a submenu of choices. Changes are written to
// application properties immediately and the face picks them up on its next
// update. Slot settings are stored as numeric ids (SLOT_IDS) so values never
// suffer float/string coercion surprises.

import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Lang;
import Toybox.Math;

// Slot ids in menu order; matches the list entries in properties.xml.
// ids 1..19 map to SLOT_IDS[n-1]; 20 = off. 0 is reserved as "never set"
// so values written by older buggy builds are treated as unset.
const SLOT_IDS = ["hr", "stp", "alt", "bar", "tmp", "wx", "bat",
                  "cal", "evt", "sun", "set", "str", "bb", "slp", "spo2",
                  "int", "flr", "ntf", "tz"];

const SLOT_LABELS = ["Heart rate", "Steps", "Altitude", "Barometer",
                     "Temperature", "Weather", "Battery", "Calories", "Calendar",
                     "sunrise/sunset", "Sunset", "Stress", "Body Battery", "Sleep score",
                     "Pulse ox", "Intensity minutes", "Floors climbed", "Notifications",
                     "Second time zone"];

const THEME_LABELS = ["Normal (pale grey)", "Stealth red", "Stealth green"];

const SLOT_DEFAULTS = [2, 3, 10, 16, 19];

// ---------------------------------------------------------------- helpers

// Read a numeric property without type-coercion surprises.
function propNum(key as String, fallback as Number) as Number {
    return propNumRange(key, fallback, -1000000, 1000000);
}

// Range-validated property read: garbage/stale values fall back to the default.
function propNumRange(key as String, fallback as Number, lo as Number, hi as Number) as Number {
    try {
        var v = Application.Properties.getValue(key);
        if (v == null) {
            return fallback;
        }
        var n = null;
        if (v instanceof Lang.Number) {
            n = v as Number;
        } else if (v instanceof Lang.String) {
            n = strToNum(v as String);
        }
        if (n == null || n < lo || n > hi) {
            return fallback;
        }
        return n;
    } catch (ex instanceof Lang.Exception) {
        return fallback;
    }
}

function digitVal(ch as String) as Number {
    if (ch.equals("0")) { return 0; }
    if (ch.equals("1")) { return 1; }
    if (ch.equals("2")) { return 2; }
    if (ch.equals("3")) { return 3; }
    if (ch.equals("4")) { return 4; }
    if (ch.equals("5")) { return 5; }
    if (ch.equals("6")) { return 6; }
    if (ch.equals("7")) { return 7; }
    if (ch.equals("8")) { return 8; }
    if (ch.equals("9")) { return 9; }
    return 0;
}

function strToNum(s as String) as Number or Null {
    var neg = false;
    var i = 0;
    if (s.length() > 0 && s.substring(0, 1) == "-") {
        neg = true;
        i = 1;
    }
    var n = 0;
    var digits = 0;
    for (; i < s.length(); i++) {
        var ch = s.substring(i, i + 1);
        if (ch.equals("0") || ch.equals("1") || ch.equals("2") || ch.equals("3") || ch.equals("4") ||
            ch.equals("5") || ch.equals("6") || ch.equals("7") || ch.equals("8") || ch.equals("9")) {
            n = n * 10 + digitVal(ch);
            digits++;
        }
    }
    if (digits == 0) {
        return null;
    }
    if (neg) {
        n = -n;
    }
    return n;
}

function digitChar(d as Number) as String {
    if (d == 0) { return "0"; }
    if (d == 1) { return "1"; }
    if (d == 2) { return "2"; }
    if (d == 3) { return "3"; }
    if (d == 4) { return "4"; }
    if (d == 5) { return "5"; }
    if (d == 6) { return "6"; }
    if (d == 7) { return "7"; }
    if (d == 8) { return "8"; }
    if (d == 9) { return "9"; }
    return "?";
}

function intToStr(n as Number) as String {
    if (n < 0) {
        return "-" + intToStr(-n);
    }
    var tens = Math.floor(n / 10);
    var ones = n - tens * 10;
    if (tens > 0) {
        return digitChar(tens) + digitChar(ones);
    }
    return digitChar(ones);
}

// Map a stored numeric slot id back to its string id.
function slotIdFromNum(n as Number, fallback as String) as String {
    // Explicit chain: indexing an array by a runtime Number can throw at
    // runtime (float index), and stale stored values must never crash the face.
    if (n == 20) { return "off"; }
    if (n == 1) { return "hr"; }
    if (n == 2) { return "stp"; }
    if (n == 3) { return "alt"; }
    if (n == 4) { return "bar"; }
    if (n == 5) { return "tmp"; }
    if (n == 6) { return "wx"; }
    if (n == 7) { return "bat"; }
    if (n == 8) { return "cal"; }
    if (n == 9) { return "evt"; }
    if (n == 10) { return "sun"; }
    if (n == 11) { return "set"; }
    if (n == 12) { return "str"; }
    if (n == 13) { return "bb"; }
    if (n == 14) { return "slp"; }
    if (n == 15) { return "spo2"; }
    if (n == 16) { return "int"; }
    if (n == 17) { return "flr"; }
    if (n == 18) { return "ntf"; }
    if (n == 19) { return "tz"; }
    return fallback;
}

function slotLabelForNum(n as Number) as String {
    return slotLabelForId(slotIdFromNum(n, "off"));
}

function slotLabelForId(id as String) as String {
    var idx = SLOT_IDS.indexOf(id);
    if (idx < 0) {
        return "--";
    }
    return SLOT_LABELS[idx];
}

function tzLabelStr(n as Number) as String {
    if (n == 0) {
        return "UTC";
    }
    if (n > 0) {
        return "UTC+" + intToStr(n);
    }
    return "UTC-" + intToStr(-n);
}

// ---------------------------------------------------------------- menus

class SettingsMenu {

    static function titles() {
        return [Rez.Strings.slot1Title, Rez.Strings.slot2Title,
                Rez.Strings.slot3Title, Rez.Strings.slot4Title,
                Rez.Strings.slot5Title];
    }

    // Top-level menu: one entry per slot + TZ offset + theme.
    static function topMenu() as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.appName});
        var titles = titles();
        for (var i = 0; i < 5; i++) {
            var id = propNumRange("slot" + (i + 1).toString(), SLOT_DEFAULTS[i], 1, 20);
            menu.addItem(new WatchUi.MenuItem(titles[i],
                                              slotLabelForNum(id), i, null));
        }
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.tzTitle,
                                          tzLabelStr(propNumRange("tzOffset", 2, -12, 14)),
                                          100, null));
        var t = propNumRange("stealth", 0, 0, 2);
        var themeLabel = THEME_LABELS[0];
        if (t == 1) {
            themeLabel = THEME_LABELS[1];
        } else if (t == 2) {
            themeLabel = THEME_LABELS[2];
        }
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.stealthTitle, themeLabel, 200, null));
        return menu;
    }

    // Submenu with the 20 slot choices.
    static function slotMenu(slot as Number) as WatchUi.Menu2 {
        var titles = titles();
        var menu = new WatchUi.Menu2({:title => titles[slot]});
        menu.addItem(new WatchUi.MenuItem("Off", null, 20, null));
        for (var i = 0; i < SLOT_IDS.size(); i++) {
            menu.addItem(new WatchUi.MenuItem(SLOT_LABELS[i], null, i + 1, null));
        }
        return menu;
    }

    // Submenu with UTC offsets -12..+14.
    static function tzMenu() as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.tzTitle});
        for (var o = -12; o <= 14; o++) {
            menu.addItem(new WatchUi.MenuItem(tzLabelStr(o), null, o, null));
        }
        return menu;
    }

    // Submenu with the three palette themes.
    static function themeMenu() as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.stealthTitle});
        for (var i = 0; i < 3; i++) {
            menu.addItem(new WatchUi.MenuItem(THEME_LABELS[i], null, i, null));
        }
        return menu;
    }

    // Push a submenu for a top-level selection.
    static function openSubmenu(id) as Void {
        if (id == 100) {
            WatchUi.pushView(tzMenu(), new SettingsMenuDelegate("tz", 0), WatchUi.SLIDE_LEFT);
        } else if (id == 200) {
            WatchUi.pushView(themeMenu(), new SettingsMenuDelegate("theme", 0), WatchUi.SLIDE_LEFT);
        } else if (id >= 0 && id < 5) {
            WatchUi.pushView(slotMenu(id), new SettingsMenuDelegate("slot", id), WatchUi.SLIDE_LEFT);
        }
    }

    // Apply a submenu choice and return to the top menu showing fresh values.
    static function choose(mode, slot, value) as Void {
        var key = "stealth";
        var vs = "null";
        if (value != null) {
            vs = value.toString();
        }
        try {
            if (mode.equals("slot")) {
                key = "slot" + (slot + 1).toString();
                Application.Properties.setValue(key, value);
            } else if (mode.equals("tz")) {
                key = "tzOffset";
                Application.Properties.setValue(key, value);
            } else {
                Application.Properties.setValue(key, value);
            }
            var back = Application.Properties.getValue(key);
            var bs = "null";
            if (back != null) {
                bs = back.toString();
            }
            Dbg.set("set " + key + "=" + vs + " rb=" + bs);
        } catch (ex instanceof Lang.Exception) {
            Dbg.set("ERR set " + key + "=" + vs);
        }
        // Let the face re-read the properties once and mark its cache dirty.
        getApp().onSettingsChanged();
        WatchUi.switchToView(topMenu(), new SettingsTopDelegate(), WatchUi.SLIDE_RIGHT);
        WatchUi.requestUpdate();
    }
}

// Delegate for the top-level menu.
class SettingsTopDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(menuItem as WatchUi.MenuItem) as Void {
        SettingsMenu.openSubmenu(menuItem.getId());
    }

}

// Delegate for the slot / TZ / theme submenus.
class SettingsMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _mode;
    private var _slot;

    function initialize(mode, slot) {
        Menu2InputDelegate.initialize();
        _mode = mode;
        _slot = slot;
    }

    function onSelect(menuItem as WatchUi.MenuItem) as Void {
        SettingsMenu.choose(_mode, _slot, menuItem.getId());
    }

}
