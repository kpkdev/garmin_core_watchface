// On-watch settings menu for the watch face.
//
// Opened from the watch face (tap) or from the system watch-face settings
// entry via AppBase.getSettingsView(). Menu2-based: top level lists the five
// complication slots, the second time zone offset and the stealth theme;
// each item opens a submenu of choices. Changes are written to application
// properties immediately and the face picks them up on its next update.

import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Lang;

// Slot option labels, index = property value (see resources/properties.xml)
const SLOT_LABELS = [
    "Off", "Heart rate", "Steps", "Altitude", "Barometer",
    "Temperature", "Weather", "Battery", "Calories", "Calendar",
    "Sunrise", "Sunset", "Stress", "Body Battery", "Sleep score",
    "Pulse ox", "Intensity minutes", "Floors climbed", "Notifications",
    "Second time zone"
];

const THEME_LABELS = ["Normal (pale grey)", "Stealth red", "Stealth green"];

class SettingsMenu {

    // Top-level menu: one entry per slot + TZ offset + theme.
    static function topMenu() as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.appName});
        var titles = [
            Rez.Strings.slot1Title, Rez.Strings.slot2Title, Rez.Strings.slot3Title,
            Rez.Strings.slot4Title, Rez.Strings.slot5Title
        ];
        for (var i = 0; i < 5; i++) {
            var key = "slot" + (i + 1).toString();
            var cur = Application.Properties.getValue(key) as Number;
            menu.addItem(new WatchUi.MenuItem(titles[i], SLOT_LABELS[cur], i, null));
        }
        var tz = Application.Properties.getValue("tzOffset") as Number;
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.tzTitle, tzLabel(tz), 100, null));
        var theme = Application.Properties.getValue("stealth") as Number;
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.stealthTitle, THEME_LABELS[theme], 200, null));
        return menu;
    }

    // Submenu with the 20 slot choices. _slot = slot index (0..4).
    static function slotMenu(slot as Number) as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.slot5Title});
        for (var i = 0; i < 20; i++) {
            menu.addItem(new WatchUi.MenuItem(SLOT_LABELS[i], null, i, null));
        }
        return menu;
    }

    // Submenu with UTC offsets -12..+14.
    static function tzMenu() as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.tzTitle});
        for (var o = -12; o <= 14; o++) {
            menu.addItem(new WatchUi.MenuItem(tzLabel(o), null, o, null));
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

    static function tzLabel(o as Number) as String {
        if (o == 0) {
            return "UTC";
        }
        if (o > 0) {
            return Lang.format("UTC+$1$", [o]);
        }
        return Lang.format("UTC$1$", [o]);
    }

    // Push a submenu for a top-level selection.
    static function openSubmenu(id) as Void {
        if (id < 5) {
            WatchUi.pushView(slotMenu(id), new SettingsMenuDelegate("slot", id), WatchUi.SLIDE_LEFT);
        } else if (id == 100) {
            WatchUi.pushView(tzMenu(), new SettingsMenuDelegate("tz", 0), WatchUi.SLIDE_LEFT);
        } else {
            WatchUi.pushView(themeMenu(), new SettingsMenuDelegate("theme", 0), WatchUi.SLIDE_LEFT);
        }
    }

    // Apply a submenu choice and return to the top menu showing fresh values.
    static function choose(mode, slot, value) as Void {
        if (mode == "slot") {
            Application.Properties.setValue("slot" + (slot + 1).toString(), value);
        } else if (mode == "tz") {
            Application.Properties.setValue("tzOffset", value);
        } else {
            Application.Properties.setValue("stealth", value);
        }
        WatchUi.switchToView(topMenu(), new SettingsTopDelegate(), WatchUi.SLIDE_RIGHT);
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