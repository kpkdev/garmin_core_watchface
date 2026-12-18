// Suunto Core style watch face for fenix 8 (AMOLED + Solar/MIP).
//
// Layout (fractions of screen width S, matching the Suunto Core look):
//   - lime/white 12-o'clock triangle + 3/9 o'clock ticks
//   - date complication in a subtle band at the top
//   - big hand-drawn dot-matrix HH:MM in a band in the middle
//     (glyphs extracted from the Suunto LCD font, see tools/gen_glyphs.py)
//   - a row of four user-configurable complications (value + label)
//   - a second band below with a fifth slot, defaulted to a second
//     time zone (UTC offset configurable in settings)
//   - Garmin wordmark near the bottom
//
// All five slots are user configurable in the Connect IQ app settings;
// the bottom slot doubles as the second time zone ("UTC+n" via settings).

import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Math;
import Toybox.ActivityMonitor;
import Toybox.Complications;
import Toybox.Time;
import Toybox.Lang;

const DBG_ON = false;

class SuuntoCoreApp extends Application.AppBase {

    private var _view = null;

    function initialize() {
        AppBase.initialize();
        _view = new SuuntoCoreView();
    }

    function onStart(state as Dictionary?) as Void {
        if (_view != null) {
            _view.onSettingsChanged();
        }
    }

    // Phone-side settings changed: forward to the face so it re-reads the
    // properties once and marks its cache dirty.
    function onSettingsChanged() as Void {
        if (_view != null) {
            _view.onSettingsChanged();
        }
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        // Tap on the face opens the on-watch settings menu.
        if (_view == null) {
            _view = new SuuntoCoreView();
        }
        return [_view, new FaceTapDelegate()];
    }

    // On-watch settings UI (Menu2-based); also used by the system
    // watch-face settings entry via openAppSettingsEditor().
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return [SettingsMenu.topMenu(), new SettingsTopDelegate()];
    }

}

// Tap anywhere on the face opens the on-watch settings menu. The system
// settings editor (getSettingsView) is only reachable from the Connect IQ
// app / Garmin Express, so the menu is pushed directly here.
class FaceTapDelegate extends WatchUi.WatchFaceDelegate {

    function initialize() {
        WatchFaceDelegate.initialize();
    }

    function onTap(clickEvent as ClickEvent) as Lang.Boolean {
        openSettings();
        return true;
    }

    function openSettings() as Void {
        WatchUi.pushView(SettingsMenu.topMenu(), new SettingsTopDelegate(), WatchUi.SLIDE_UP);
    }

}

function getApp() as SuuntoCoreApp {
    return Application.getApp() as SuuntoCoreApp;
}

class SuuntoCoreView extends WatchUi.WatchFace {

    // Suunto Core inspired palette (flat colours only - safe on 64-colour MIP)
    const BG_COLOR    = 0x0D0F0D;  // near-black background
    const DIGIT_COLOR = 0xD8DDD0;  // pale grey-green digits
    const MARK_COLOR  = 0xD6DAD2;  // near-white marker / ticks
    const GREY_COLOR  = 0x929890;  // muted grey (complication labels)
    // Stealth palettes: pure saturated red/green so both themes read
    // clearly on the MIP display.
    const RED_COLOR   = 0xFF0000;  // bright red
    const GREEN_COLOR = 0x00FF00;  // bright green

    // Layout fractions of screen width S
    const DATE_BAND_Y0 = 0.194;
    const DATE_BAND_Y1 = 0.294;
    const COMP_VAL_Y   = 0.700;   // optical centre of comp values (below labels)
    const COMP_LAB_Y   = 0.632;   // optical centre of comp labels (above values)
    const TZ_VAL_Y     = 0.8015;
    const WORDMARK_Y   = 0.895;

    private var _glyphs as GlyphData;
    private var _wmSmall as WatchUi.BitmapResource or Null;
    private var _wmLarge as WatchUi.BitmapResource or Null;
    private var _dateId as Complications.Id;
    private var _slotIds as Array<String>;
    private var _subbed as Array<Complications.Id>;
    private var _slotKey as String = "";
    private var _lastMinute as Number = -1;
    private var _theme = 0;
    private var _tzOffset as Number = 2;
    private var _dbgDone = false;
    private var _lastCompUpdate as Number = 0;
    // Full-screen cache of the latest minute.  onUpdate() only blits this
    // instead of rebuilding the face from scratch.
    private var _cache as Graphics.BufferedBitmapReference or Null;
    private var _cacheDirty = true;
    private var _cacheMinute as Number = -1;
    private var _cacheTheme = -1;
    // Large-time glyph bitmaps, keyed by glyph, cell size, colour and
    // sub-pixel origin.  Built on first use and reused every minute.
    private var _timeGlyphs as Dictionary = {};
    // High power mode = screen at full brightness after a gesture / returning
    // to the face. HR is only refreshed while this is true (saves power).
    private var _highPower = true;
    private var _hrCache;
    private var _hrId;
    // "Next sun event" slot state: label ("SUN"/"SET") + HH:MM, refreshed on
    // every update so the slot flips to whichever event comes next.
    private var _sunNextLab = "SUN";
    private var _sunNextVal = "--";

    function initialize() {
        WatchFace.initialize();
        _glyphs = new GlyphData();
        _dateId = new Complications.Id(Complications.COMPLICATION_TYPE_WEEKDAY_MONTHDAY);
        _slotIds = ["alt", "bar", "stp", "hr", "tz"];
        _subbed = [];
    }

    function onLayout(dc as Dc) as Void {
        Complications.subscribeToUpdates(_dateId);
        Complications.registerComplicationChangeCallback(method(:onComplicationChange));
        syncSlots();
        buildCache(dc.getWidth(), dc.getHeight());
    }

    function onShow() as Void {
        _highPower = true;
        if (_hrId == null) {
            _hrId = new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE);
        }
        WatchUi.requestUpdate();
    }

    function onHide() as Void {
    }

    // System drops to low power after ~10s without a gesture: stop live HR
    // refreshes; the last value stays on screen until the next gesture.
    // The system's once-a-second / once-a-minute onUpdate calls drive the
    // face, so no app-level Timer is needed.
    function onEnterSleep() as Void {
        _highPower = false;
        _cacheDirty = true;
    }

    // Gesture / wake: back to full brightness, refresh HR immediately.
    function onExitSleep() as Void {
        _highPower = true;
        _cacheDirty = true;
        WatchUi.requestUpdate();
    }

    // Complication changed - throttle redraws so a live heart-rate feed can't
    // repaint the MIP every second and drain the solar battery.
    function onComplicationChange(id as Complications.Id) as Void {
        // HR only refreshes while the screen is at full brightness
        if (_hrId != null and id.equals(_hrId) and !_highPower) {
            return;
        }
        var ct = System.getClockTime();
        var now = ct.hour * 3600 + ct.min * 60 + ct.sec;
        if ((now - _lastCompUpdate >= 10) || (now < _lastCompUpdate)) {
            _lastCompUpdate = now;
            _cacheDirty = true;
            WatchUi.requestUpdate();
        }
    }

    // ---------------------------------------------------------------- settings

    // Settings are read once here (at start, on phone changes and after an
    // on-watch menu choice) - never from onUpdate.
    function onSettingsChanged() as Void {
        var a = slotIdFromNum(propNumRange("slot1", 2, 1, 20), "stp");
        var b = slotIdFromNum(propNumRange("slot2", 3, 1, 20), "alt");
        var c = slotIdFromNum(propNumRange("slot3", 10, 1, 20), "sun");
        var d = slotIdFromNum(propNumRange("slot4", 16, 1, 20), "int");
        var e = slotIdFromNum(propNumRange("slot5", 19, 1, 20), "tz");
        _slotIds = [a, b, c, d, e];
        _tzOffset = propNumRange("tzOffset", 2, -12, 14);
        _theme = propNumRange("stealth", 0, 0, 2);
        _slotKey = "";
        _cacheDirty = true;
        syncSlots();
        WatchUi.requestUpdate();
    }

    // Re-subscribe complications when the (already cached) slot settings change.
    function syncSlots() as Void {
        var a = _slotIds[0];
        var b = _slotIds[1];
        var c = _slotIds[2];
        var d = _slotIds[3];
        var e = _slotIds[4];
        var key = a + "," + b + "," + c + "," + d + "," + e +
                  "," + intToStr(_tzOffset);
        if (key == _slotKey) {
            return;
        }
        _slotKey = key;
        _cacheDirty = true;

        for (var j = 0; j < _subbed.size(); j++) {
            Complications.unsubscribeFromUpdates(_subbed[j]);
        }
        _subbed = [];
        for (var k = 0; k < 5; k++) {
            var cid = slotCompId(_slotIds[k]);
            if (cid != null) {
                Complications.subscribeToUpdates(cid as Complications.Id);
                _subbed.add(cid as Complications.Id);
            }
        }
        // The "next sun" slot reads both sun complications, so subscribe to
        // the other one as well when only one of the two is in a slot.
        var hasSun = false;
        var hasSet = false;
        for (var k = 0; k < 5; k++) {
            if (_slotIds[k].equals("sun")) {
                hasSun = true;
            }
            if (_slotIds[k].equals("set")) {
                hasSet = true;
            }
        }
        if (hasSun and !hasSet) {
            var cid2 = slotCompId("set");
            if (cid2 != null) {
                Complications.subscribeToUpdates(cid2 as Complications.Id);
                _subbed.add(cid2 as Complications.Id);
            }
        }
    }

    // Slot id -> complication type id, or null for "off" / "tz".
    function slotCompId(id as String) as Complications.Id or Null {
        if (id.equals("hr")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE);
        } else if (id.equals("stp")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_STEPS);
        } else if (id.equals("alt")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_ALTITUDE);
        } else if (id.equals("bar")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE);
        } else if (id.equals("tmp")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE);
        } else if (id.equals("wx")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_CURRENT_WEATHER);
        } else if (id.equals("bat")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_BATTERY);
        } else if (id.equals("cal")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_CALORIES);
        } else if (id.equals("evt")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_CALENDAR_EVENTS);
        } else if (id.equals("sun")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_SUNRISE);
        } else if (id.equals("set")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_SUNSET);
        } else if (id.equals("str")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_STRESS);
        } else if (id.equals("bb")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_BODY_BATTERY);
        } else if (id.equals("slp")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_SLEEP_SCORE);
        } else if (id.equals("spo2")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_PULSE_OX);
        } else if (id.equals("int")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_INTENSITY_MINUTES);
        } else if (id.equals("flr")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_FLOORS_CLIMBED);
        } else if (id.equals("ntf")) {
            return new Complications.Id(Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT);
        }
        return null;
    }

    function slotLabel(id as String) as String {
        if (id.equals("hr"))  { return "HR"; }
        if (id.equals("stp")) { return "STEPS"; }
        if (id.equals("alt")) { return "ALT"; }
        if (id.equals("bar")) { return "BARO"; }
        if (id.equals("tmp")) { return "TEMP"; }
        if (id.equals("wx"))  { return "WX"; }
        if (id.equals("bat")) { return "BAT"; }
        if (id.equals("cal")) { return "CAL"; }
        if (id.equals("evt")) { return "EVT"; }
        if (id.equals("sun")) { return "SUN"; }
        if (id.equals("set")) { return "SET"; }
        if (id.equals("str")) { return "STRS"; }
        if (id.equals("bb"))  { return "BBAT"; }
        if (id.equals("slp")) { return "SLP"; }
        if (id.equals("spo2")){ return "SPO2"; }
        if (id.equals("int")) { return "INT"; }
        if (id.equals("flr")) { return "FLR"; }
        if (id.equals("ntf")) { return "NTF"; }
        if (id.equals("tz"))  { return "TZ"; }
        if (id.equals("off")) { return "OFF"; }
        return "--";
    }

    // ------------------------------------------------------------- complication

    function compValue(id as Complications.Id) as String {
        try {
            var comp = Complications.getComplication(id);
            if (comp != null && comp.value != null) {
                var v = comp.value;
                if (v instanceof Lang.String) {
                    return v;
                }
                // Numbers and custom value objects (e.g. doubles) must reach
                // the formatter as their plain string form, never locale
                // formatted.
                return v.toString();
            }
        } catch (ex instanceof Lang.Exception) {
            return "--";
        }
        return "--";
    }

    // Second time zone: UTC offset from settings, computed from UTC now.
    function tzTimeString(offsetHours) as String {
        var t = Time.now().value() + offsetHours * 3600;
        var day = Math.floor(t / 86400);
        var rem = t - day * 86400;
        var hh = Math.floor(rem / 3600);
        var mm = Math.floor((rem - hh * 3600) / 60);
        return pad2(hh) + ":" + pad2(mm);
    }

    function pad2(v) as String {
        var s = Lang.format("$1$", [v]);
        if (v < 10) {
            s = "0" + s;
        }
        return s;
    }

    // Abbreviate a value above 999 with a "k" suffix, rounded to one decimal
    // of k: 10329 -> "10.3k", 1000 -> "1.0k".
    function kFormat(n as Number) as String {
        var tenths = Math.round(n / 100);
        var whole = Math.floor(tenths / 10);
        var frac = tenths - whole * 10;
        return numToStr(whole) + "." + digitChar(frac) + "k";
    }

    // Integer to a decimal string without locale separators, any size.
    function numToStr(n as Number) as String {
        if (n < 0) {
            return "-" + numToStr(-n);
        }
        if (n < 10) {
            return digitChar(n);
        }
        var t = Math.floor(n / 10);
        return numToStr(t) + digitChar(n - t * 10);
    }

    // ------------------------------------------------------------- glyph text

    // Width of a string in cell units (glyph columns + 1 cell gap).
    function glyphCells(str as String) {
        if (str == null) {
            return 0;
        }
        var total = 0;
        var n = 0;
        for (var i = 0; i < str.length(); i++) {
            var ch = str.substring(i, i + 1);
            var g = _glyphs.glyph(ch);
            var w = 3;
            if (g != null) {
                w = g[0];
            }
            total = total + w;
            n = n + 1;
        }
        if (n > 1) {
            total = total + (n - 1);
        }
        return total;
    }

    // Cell size that fits maxFrac of screen width; never above baseCell.
    function cellFor(str as String, baseCell, maxFrac, s) {
        var cells = glyphCells(str);
        if (cells <= 0) {
            return baseCell;
        }
        var c = maxFrac * s / cells;
        if (c > baseCell) {
            c = baseCell;
        }
        if (c < 1.5) {
            c = 1.5;
        }
        return c;
    }

    // Draw str centred on xc, cap-height block vertically centred on cy.
    function drawGlyphsCentered(dc as Dc, xc, cy, str as String,
                                baseCell, maxFrac, s,
                                color) as Void {
        var cell = cellFor(str, baseCell, maxFrac, s);
        var total = glyphCells(str) * cell;
        var x = xc - total / 2;
        var ytop = cy - 4.5 * cell;   // cap rows are grid rows 1..7
        drawGlyphsLeft(dc, x, ytop, str, cell, color);
    }

    // Draw str starting at left x with the window top at ytop.
    function drawGlyphsLeft(dc as Dc, x, ytop, str as String,
                            cell, color) as Void {
        if (str == null) {
            return;
        }
        dc.setColor(color, BG_COLOR);
        var cx = x;
        for (var i = 0; i < str.length(); i++) {
            var ch = str.substring(i, i + 1);
            var g = _glyphs.glyph(ch);
            if (g == null) {
                cx = cx + 3 * cell;
                continue;
            }
            var w = g[0] as Number;
            for (var r = 0; r < 10; r++) {
                var mask = g[1 + r] as Number;
                if (mask == 0) {
                    continue;
                }
                for (var c = 0; c < w; c++) {
                    if ((mask & (1 << c)) != 0) {
                        dc.fillRectangle(cx + c * cell, ytop + r * cell, cell, cell);
                    }
                }
            }
            cx = cx + (w + 1) * cell;
        }
    }

    // ------------------------------------------------------------------ cache

    function buildCache(w as Number, h as Number) as Void {
        // MIP: the face only ever uses these six flat colours, so one small
        // palette covers every theme.  AMOLED: a full-colour cache is within
        // the device's memory budget, so use it and keep the exact artwork
        // colours; if it does not fit, fall back to the smaller palette cache.
        var palette = [BG_COLOR, DIGIT_COLOR, MARK_COLOR, GREY_COLOR,
                       RED_COLOR, GREEN_COLOR];
        _cache = null;
        if (w > 280) {
            try {
                _cache = Graphics.createBufferedBitmap({
                    :width => w,
                    :height => h
                });
            } catch (ex instanceof Lang.Exception) {
                _cache = null;
            }
        }
        if (_cache == null) {
            try {
                _cache = Graphics.createBufferedBitmap({
                    :width => w,
                    :height => h,
                    :palette => palette
                });
            } catch (ex instanceof Lang.Exception) {
                _cache = null;
            }
        } else {
        }
        _cacheDirty = true;
        _cacheMinute = -1;
        _cacheTheme = -1;
    }

    function rebuildCache(ct) as Void {
        _cacheDirty = false;
        _cacheMinute = ct.min;
        _cacheTheme = _theme;
        if (_cache == null) {
            return;
        }
        var bmp = _cache.get() as Graphics.BufferedBitmap;
        if (bmp == null) {
            return;
        }
        var dc = bmp.getDc();
        var w = dc.getWidth();
        var s = w;
        var cx = w / 2;
        dc.setColor(BG_COLOR, BG_COLOR);
        dc.clear();
        refreshSunNext();
        drawMarkers(dc, cx, s);
        drawDate(dc, cx, s);
        drawTime(dc, cx, s);
        drawCompRow(dc, cx, s);
        drawTzRow(dc, cx, s);
        if (DBG_ON) {
            drawDebug(dc, cx, s);
        }
    }

    // ------------------------------------------------------------------- draw

    // TEMPORARY self-test: round-trip property writes/reads on first update,
    // then restore the originals, and show the result in the debug overlay.
    function selfTest() as Void {
        var msg = "";
        var orig = null;
        try {
            orig = Application.Properties.getValue("slot1");
        } catch (ex instanceof Lang.Exception) {
            msg = msg + "r1=ERR ";
        }
        var os = "nil";
        if (orig != null) {
            os = orig.toString();
        }
        var ok = "ok";
        try {
            Application.Properties.setValue("slot1", 7);
            var rb = Application.Properties.getValue("slot1");
            if (rb != 7) {
                ok = "rb=" + rb.toString();
            }
        } catch (ex instanceof Lang.Exception) {
            ok = "ERR";
        }
        var ok2 = "ok";
        try {
            Application.Properties.setValue("stealth", 2);
            var rb2 = Application.Properties.getValue("stealth");
            if (rb2 != 2) {
                ok2 = "rb=" + rb2.toString();
            }
        } catch (ex instanceof Lang.Exception) {
            ok2 = "ERR";
        }
        msg = msg + "s1=" + os + " w1=" + ok + " w2=" + ok2;
        try {
            if (orig != null) {
                Application.Properties.setValue("slot1", orig);
            }
            Application.Properties.setValue("stealth", 0);
            var rb3 = Application.Properties.getValue("slot1");
            var rb4 = Application.Properties.getValue("stealth");
            msg = msg + " res=" + rb3.toString() + "," + rb4.toString();
        } catch (ex instanceof Lang.Exception) {
            msg = msg + " res=ERR";
        }
        Dbg.set(msg);
    }

    function onUpdate(dc as Dc) as Void {
        if (DBG_ON && !_dbgDone) {
            _dbgDone = true;
            selfTest();
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        var s = w;          // square face: width drives the layout
        var cx = w / 2;

        if (_cache == null) {
            buildCache(w, h);
        }
        var ct = System.getClockTime();
        if (ct.min != _cacheMinute) {
            _cacheDirty = true;
        }
        if (_cache != null) {
            if (_cacheDirty) {
                rebuildCache(ct);
            }
            dc.drawBitmap(0, 0, _cache);
        } else {
            // No cache memory available: fall back to the old full redraw.
            dc.setColor(BG_COLOR, BG_COLOR);
            dc.clear();
            refreshSunNext();
            drawMarkers(dc, cx, s);
            drawDate(dc, cx, s);
            drawTime(dc, cx, s);
            drawCompRow(dc, cx, s);
            drawTzRow(dc, cx, s);
            if (DBG_ON) {
                drawDebug(dc, cx, s);
            }
            _cacheDirty = false;
            _cacheMinute = ct.min;
            _cacheTheme = _theme;
        }
        _lastMinute = ct.min;
    }

    // Light triangle at 12 o'clock + ticks at 3 and 9 o'clock.
    function drawMarkers(dc as Dc, cx, s) as Void {
        var cy = s / 2;
        dc.setColor(_theme == 0 ? MARK_COLOR : colPrimary(), BG_COLOR);
        var my = s * 0.058;
        var mw = s / 32;
        if (mw < 9) { mw = 9; }
        var mh = s / 22;
        if (mh < 12) { mh = 12; }
        dc.fillPolygon([[cx - mw / 2, my], [cx + mw / 2, my], [cx, my + mh]]);
        var r = s / 2;
        var r1 = r * 0.895;
        var r2 = r * 0.855;
        var th = s / 120;
        if (th < 2) { th = 2; }
        dc.fillRectangle(cx + r2, cy - th / 2, r1 - r2, th);
        dc.fillRectangle(cx - r1, cy - th / 2, r1 - r2, th);
    }

    // Date complication in the top band.
    function drawDate(dc as Dc, cx, s) as Void {
        var txt = compValue(_dateId);
        drawGlyphsCentered(dc, cx, s * (DATE_BAND_Y0 + DATE_BAND_Y1) / 2, txt,
                           s * 0.0145, 0.84, s, colPrimary());
    }

    // Big dot-matrix HH:MM in the middle band.  Each glyph is pre-rendered
    // once into a small bitmap and then blitted, instead of issuing hundreds
    // of fillRectangle calls every time the cache is rebuilt.
    function drawTime(dc as Dc, cx, s) as Void {
        var ct = System.getClockTime();
        var txt = pad2(ct.hour) + ":" + pad2(ct.min);
        var cell = s * 0.033;
        var maxc = 0.90 * s / glyphCells(txt);
        if (maxc < cell) { cell = maxc; }
        drawTimeGlyphs(dc, cx, s * 0.456, txt, cell, 1.0, s, colPrimary());
    }

    function drawTimeGlyphs(dc as Dc, xc, cy, str as String,
                            baseCell, maxFrac, s, color) as Void {
        if (str == null) {
            return;
        }
        var cell = cellFor(str, baseCell, maxFrac, s);
        var total = glyphCells(str) * cell;
        var x = xc - total / 2;
        var ytop = cy - 4.5 * cell;
        var cx = x;
        for (var i = 0; i < str.length(); i++) {
            var ch = str.substring(i, i + 1);
            var g = _glyphs.glyph(ch);
            if (g == null) {
                cx = cx + 3 * cell;
                continue;
            }
            var w = g[0] as Number;
            drawTimeGlyph(dc, ch, g, cx, ytop, cell, color);
            cx = cx + (w + 1) * cell;
        }
    }

    // Blit the cached glyph bitmap for one character.  The bitmap is created
    // the first time this (glyph, cell size, colour, sub-pixel origin) is
    // needed; the bitmaps are tiny (2-colour palette) so all of them stay
    // well inside the device budget.
    function drawTimeGlyph(dc as Dc, ch as String, g, x, ytop, cell, color) as Void {
        var fx = x - Math.floor(x);
        var fy = ytop - Math.floor(ytop);
        var key = ch + ":" + color.toString() + ":" + cell.toString() +
                  ":" + fx.toString() + ":" + fy.toString();
        var entry = _timeGlyphs[key];
        if (entry == null) {
            entry = makeTimeGlyph(g, cell, color, fx, fy);
            if (entry != null) {
                _timeGlyphs[key] = entry;
            }
        }
        if (entry != null) {
            dc.drawBitmap(Math.floor(x), Math.floor(ytop), entry);
        }
    }

    function makeTimeGlyph(g, cell, color, fx, fy) {
        var w = g[0] as Number;
        var bw = Math.ceil(w * cell + fx) + 1;
        var bh = Math.ceil(10 * cell + fy) + 1;
        if (bw < 1) { bw = 1; }
        if (bh < 1) { bh = 1; }
        var bmp = null;
        try {
            bmp = Graphics.createBufferedBitmap({
                :width => bw,
                :height => bh,
                :palette => [BG_COLOR, color]
            });
        } catch (ex instanceof Lang.Exception) {
            return null;
        }
        if (bmp == null) {
            return null;
        }
        var gd = bmp.get() as Graphics.BufferedBitmap;
        if (gd == null) {
            return null;
        }
        var d = gd.getDc();
        d.setColor(BG_COLOR, BG_COLOR);
        d.clear();
        d.setColor(color, BG_COLOR);
        for (var r = 0; r < 10; r++) {
            var mask = g[1 + r] as Number;
            if (mask == 0) {
                continue;
            }
            for (var c = 0; c < w; c++) {
                if ((mask & (1 << c)) != 0) {
                    d.fillRectangle(fx + c * cell, fy + r * cell, cell, cell);
                }
            }
        }
        return bmp;
    }

    // Four configurable complications: value over label.
    // Pretty-print a complication value: whole numbers for fractional values,
    // HH:MM for sunrise/sunset seconds-since-midnight values, and the "k"
    // abbreviation for every numeric value above 999 (10329 -> "10.3k").
    function fmtCompVal(id as String, s as String) as String {
        if (s == null) {
            return "--";
        }
        // Sun times that already arrive as "HH:MM" pass through untouched.
        if ((id.equals("sun") || id.equals("set")) && containsColon(s)) {
            return s;
        }
        var allowUnits = !(id.equals("wx") || id.equals("sun") || id.equals("set"));
        var n = parseNumberText(s, allowUnits);
        if (n == null) {
            return s;
        }
        if (id.equals("sun") || id.equals("set")) {
            if (n >= 1000) {
                var secs = n % 86400;
                if (secs < 0) {
                    secs = secs + 86400;
                }
                var hh = Math.floor(secs / 3600);
                var mm = Math.floor((secs - hh * 3600) / 60);
                return pad2(hh) + ":" + pad2(mm);
            }
            return s;
        }
        if (n > 999) {
            return kFormat(n);
        }
        var hasDot = false;
        for (var i = 0; i < s.length(); i++) {
            if (s.substring(i, i + 1).equals(".")) {
                hasDot = true;
            }
        }
        if (hasDot) {
            return numToStr(Math.round(n));
        }
        return s;
    }

    function containsColon(s as String) as Lang.Boolean {
        for (var i = 0; i < s.length(); i++) {
            if (s.substring(i, i + 1).equals(":")) {
                return true;
            }
        }
        return false;
    }

    // Parse a numeric string to Number, or null if not numeric. Handles locale
    // grouping ("10,329", "10.329", "10 329", "10'329"), decimal commas
    // ("21,5"), long decimal fractions ("4960.662598") and unicode spaces.
    // Works on UTF-8 bytes so non-ASCII spaces can never break the parse.
    function numFromString(s as String) as Number or Null {
        return parseNumberText(s, false);
    }

    // When allowUnits is true, text may carry a trailing unit ("10,329 steps")
    // and parsing stops at the first letter/symbol after the number. Leading
    // text is still rejected.
    function parseNumberText(s as String, allowUnits as Lang.Boolean) as Number or Null {
        if (s == null || s.length() == 0) {
            return null;
        }
        var bytes = s.toUtf8Array();
        var neg = false;
        var i = 0;
        if (bytes.size() > 0) {
            if (bytes[0] == 45) {
                neg = true;
                i = 1;
            } else if (bytes[0] == 43) {
                i = 1;
            }
        }
        var clean = "";
        var digits = 0;
        for (; i < bytes.size(); i++) {
            var b = bytes[i];
            if (b >= 48 and b <= 57) {
                clean = clean + digitChar(b - 48);
                digits = digits + 1;
            } else if (b == 46) {
                clean = clean + ".";
            } else if (b == 44) {
                clean = clean + ",";
            } else if (b == 32 or b == 39) {
                // space / apostrophe grouping separator, ignore
            } else if (b == 37 or b == 58) {
                // '%' or ':' -> not a plain numeric value
                return null;
            } else if (b >= 128) {
                // non-ASCII byte (unicode spaces, degree sign, ...), ignore
            } else if ((b >= 65 and b <= 90) or (b >= 97 and b <= 122)) {
                if (allowUnits and digits > 0) {
                    break;
                }
                return null;
            } else {
                if (allowUnits and digits > 0) {
                    break;
                }
                return null;
            }
        }
        if (digits == 0) {
            return null;
        }
        var dotCount = 0;
        var commaCount = 0;
        var lastDot = -1;
        var lastComma = -1;
        for (var j = 0; j < clean.length(); j++) {
            var c = clean.substring(j, j + 1);
            if (c.equals(".")) {
                dotCount = dotCount + 1;
                lastDot = j;
            } else if (c.equals(",")) {
                commaCount = commaCount + 1;
                lastComma = j;
            }
        }
        var decChar = "";
        if (dotCount > 0 and commaCount > 0) {
            if (lastDot > lastComma) {
                decChar = ".";
            } else {
                decChar = ",";
            }
        } else if (dotCount > 0) {
            if (dotCount == 1) {
                decChar = decimalOrGrouping(clean, lastDot);
            }
        } else if (commaCount > 0) {
            if (commaCount == 1) {
                decChar = decimalOrGrouping(clean, lastComma);
            }
        }
        var n = 0;
        var frac = 0;
        var div = 0;
        var seenDot = false;
        for (var k = 0; k < clean.length(); k++) {
            var c2 = clean.substring(k, k + 1);
            if (c2.equals(".") || c2.equals(",")) {
                if (decChar.length() > 0 and c2.equals(decChar) and !seenDot) {
                    seenDot = true;
                    div = 10;
                }
            } else {
                var d = digitVal(c2);
                if (seenDot) {
                    frac = frac + d / div;
                    div = div * 10;
                } else {
                    n = n * 10 + d;
                }
            }
        }
        var r = n + frac;
        if (neg) {
            return -r;
        }
        return r;
    }

    // One separator can mean a decimal point ("21,5") or a thousands
    // separator ("10,329", "10.329"). Exactly three non-zero digits after
    // the separator and nothing else means grouping.
    function decimalOrGrouping(clean as String, sepPos as Number) as String {
        var after = clean.length() - sepPos - 1;
        var allZero = true;
        for (var j = sepPos + 1; j < clean.length(); j++) {
            if (!clean.substring(j, j + 1).equals("0")) {
                allZero = false;
            }
        }
        if (after == 3 and !allZero) {
            return "";
        }
        return clean.substring(sepPos, sepPos + 1);
    }

    // Display value for a slot: format the raw complication value through the
    // shared formatter (which handles Number, String and custom value objects
    // identically and applies the k abbreviation to any value above 999).
    function slotValue(id as String, cid as Complications.Id) as String {
        if (id.equals("stp")) {
            // Steps come from the ActivityMonitor directly when possible:
            // it is always a clean Number, immune to locale-formatted
            // complication strings.
            var steps = activityCount(id);
            if (steps != null and steps > 0) {
                if (steps > 999) {
                    return kFormat(steps);
                }
                return numToStr(steps);
            }
        }
        var raw = compValue(cid);
        var val = fmtCompVal(id, raw);
        if (val.equals(raw)) {
            // The raw text could not be turned into a number (or is an
            // unformatted integer). Count-style slots can fall back to the
            // ActivityMonitor, which always supplies a clean Number.
            var n = activityCount(id);
            if (n != null and n > 999) {
                return kFormat(n);
            }
        }
        return val;
    }

    // Numeric count values from ActivityMonitor for common large-value slots.
    function activityCount(id as String) as Number or Null {
        if (!(id.equals("stp") or id.equals("cal") or
              id.equals("flr") or id.equals("int"))) {
            return null;
        }
        try {
            var info = ActivityMonitor.getInfo();
            if (info == null) {
                return null;
            }
            if (id.equals("stp")) {
                var s = info.steps;
                if (s != null) {
                    return s as Number;
                }
            } else if (id.equals("cal")) {
                var c = info.calories;
                if (c != null) {
                    return c as Number;
                }
            } else if (id.equals("flr")) {
                var f = info.floorsClimbed;
                if (f != null) {
                    return f as Number;
                }
            } else if (id.equals("int")) {
                var am = info.activeMinutesWeek;
                if (am != null) {
                    return am.total;
                }
            }
        } catch (ex instanceof Lang.Exception) {
            return null;
        }
        return null;
    }

    // ---------------------------------------------------------- sun events

    // Seconds since midnight for a sun complication value, or null when the
    // value is missing/unparsable. Accepts the numeric seconds-since-midnight
    // the complication reports as well as a plain "HH:MM" string.
    function sunSecs(id as String) as Number or Null {
        var cid = slotCompId(id);
        if (cid == null) {
            return null;
        }
        var s = compValue(cid);
        if (s == null or s.equals("--")) {
            return null;
        }
        if (s.length() == 5 and s.substring(2, 3).equals(":")) {
            var hh = numFromString(s.substring(0, 2));
            var mm = numFromString(s.substring(3, 5));
            if (hh == null or mm == null) {
                return null;
            }
            return hh * 3600 + mm * 60;
        }
        var n = numFromString(s);
        if (n == null) {
            return null;
        }
        if (n >= 1000) {
            return n % 86400;
        }
        return n * 60;
    }

    function secsHm(secs as Number) as String {
        var hh = Math.floor(secs / 3600);
        var mm = Math.floor((secs - hh * 3600) / 60);
        return pad2(hh) + ":" + pad2(mm);
    }

    // The "sun" slot shows whichever sun event comes next: today's sunrise,
    // today's sunset, or tomorrow's sunrise once both of today's events have
    // passed. The label flips between SUN and SET accordingly.
    function refreshSunNext() as Void {
        _sunNextLab = "SUN";
        _sunNextVal = "--";
        var sunS = sunSecs("sun");
        var setS = sunSecs("set");
        if (sunS == null and setS == null) {
            return;
        }
        if (sunS == null) {
            _sunNextLab = "SET";
            _sunNextVal = secsHm(setS);
            return;
        }
        if (setS == null) {
            _sunNextVal = secsHm(sunS);
            return;
        }
        var ct = System.getClockTime();
        var now = ct.hour * 3600 + ct.min * 60 + ct.sec;
        if (now < sunS) {
            _sunNextVal = secsHm(sunS);
        } else if (now < setS) {
            _sunNextLab = "SET";
            _sunNextVal = secsHm(setS);
        } else {
            // Both of today's events are past: next up is tomorrow's sunrise.
            _sunNextVal = secsHm(sunS);
        }
    }

    function drawCompRow(dc as Dc, cx, s) as Void {
        var xs = [cx - s * 0.28, cx - s * 0.095, cx + s * 0.095, cx + s * 0.28];
        for (var i = 0; i < 4; i++) {
            var id = _slotIds[i];
            var val = "--";
            var lab = slotLabel(id);
            if (id.equals("tz")) {
                val = tzTimeString(_tzOffset);
            } else if (id.equals("sun")) {
                lab = _sunNextLab;
                val = _sunNextVal;
            } else if (!id.equals("off")) {
                var cid = slotCompId(id);
                if (cid != null) {
                    if (id.equals("hr") and _hrCache != null and !_highPower) {
                        val = _hrCache;
                    } else {
                        val = slotValue(id, cid);
                        if (id.equals("hr")) {
                            _hrCache = val;
                        }
                    }
                }
            }
            drawGlyphsCentered(dc, xs[i], s * COMP_VAL_Y, val, s * 0.0085, 0.16, s, colPrimary());
            drawGlyphsCentered(dc, xs[i], s * COMP_LAB_Y, lab,
                               s * 0.0080, 0.15, s, colSecondary());
        }
    }

    // Fifth slot: band with a left label and the value (second time zone
    // by default, any other complication selectable in settings).
    function drawTzRow(dc as Dc, cx, s) as Void {
        var id = _slotIds[4];
        var off = _tzOffset;
        var lab = "TZ";
        var val = "--";
        if (id.equals("tz")) {
            lab = tzLabelStr(off);
            val = tzTimeString(off);
        } else if (id.equals("sun")) {
            lab = _sunNextLab;
            val = _sunNextVal;
        } else if (!id.equals("off")) {
            lab = slotLabel(id);
            var cid = slotCompId(id);
            if (cid != null) {
                val = slotValue(id, cid);
            }
        }
        var labCell = s * 0.0080;
        drawGlyphsLeft(dc, cx - s * 0.30, s * TZ_VAL_Y - 4.5 * labCell, lab, labCell, colSecondary());
        drawGlyphsCentered(dc, cx + s * 0.05, s * TZ_VAL_Y, val, s * 0.013, 0.55, s, colPrimary());
    }

    // Stealth palette helpers: theme 1 = all-red, theme 2 = all-green.
    function colPrimary() {
        if (_theme == 1) {
            return RED_COLOR;
        }
        if (_theme == 2) {
            return GREEN_COLOR;
        }
        return DIGIT_COLOR;
    }

    function colSecondary() {
        if (_theme != 0) {
            return colPrimary();
        }
        return GREY_COLOR;
    }

    // TEMPORARY debug overlay: raw property values + last menu write.
    function drawDebug(dc as Dc, cx, s) as Void {
        var keys = ["slot1", "slot2", "slot3", "slot4", "slot5", "stealth", "tzOffset"];
        var l1 = "";
        var l2 = "";
        for (var i = 0; i < keys.size(); i++) {
            var v = "?";
            try {
                var got = Application.Properties.getValue(keys[i]);
                if (got == null) {
                    v = "nil";
                } else if (got instanceof Lang.String) {
                    v = got as String;
                } else {
                    v = Lang.format("$1$", [got as Number]);
                }
            } catch (ex instanceof Lang.Exception) {
                v = "ERR";
            }
            if (i < 3) {
                l1 = l1 + "s" + (i + 1).toString() + "=" + v + " ";
            } else if (i < 5) {
                l2 = l2 + "s" + (i + 1).toString() + "=" + v + " ";
            } else {
                l2 = l2 + "s" + (i + 1).toString() + "=" + v + " ";
            }
        }
        var l3 = Dbg.msg;
        if (l3.length() == 0) {
            l3 = "no write yet";
        }
        var l4 = _slotIds[0] + "," + _slotIds[1] + "," + _slotIds[2] + "," + _slotIds[3] + "," + _slotIds[4];
        var l5 = slotLabel(_slotIds[0]) + "," + slotLabel(_slotIds[1]) + "," + slotLabel(_slotIds[2]) + "," + slotLabel(_slotIds[3]);
        var l6 = tzLabelStr(propNumRange("tzOffset", 2, -12, 14)) + " " + tzTimeString(propNumRange("tzOffset", 2, -12, 14));
        dc.setColor(DIGIT_COLOR, BG_COLOR);
        dc.drawText(cx, s * 0.075, Graphics.FONT_SMALL, l1,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx, s * 0.115, Graphics.FONT_SMALL, l2,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx, s * 0.155, Graphics.FONT_SMALL, l3,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx, s * 0.195, Graphics.FONT_SMALL, l4,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx, s * 0.235, Graphics.FONT_SMALL, l5,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        System.println("DBG " + l1);
        System.println("DBG " + l2);
        System.println("DBG " + l3);
        System.println("DBG ids " + l4);
        System.println("DBG labs " + l5);
        System.println("DBG tz " + l6);
    }


}

// TEMPORARY debug store: shows raw property reads/writes on the face
// so on-device behaviour can be diagnosed. Remove before release.
class Dbg {
    static var msg = "";
    static function set(m as String) { msg = m; }
}
