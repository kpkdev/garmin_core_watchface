// Suunto Core style watch face for fenix 8 (AMOLED + Solar/MIP).
// Dot-matrix 5x7 time in the centre, date complication above, three
// complications below (ALT / BARO / HR), Garmin wordmark near the bottom,
// lime accents + 12 o'clock triangle and 3/9 o'clock ticks.
//
// Layout is expressed as fractions of screen width S so one layout scales
// across fenix8 43mm (416), 47mm (454), Solar 47mm (260) and 51mm (280).

import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Math;
import Toybox.Complications;
import Toybox.Timer;
import Toybox.Lang;

class SuuntoCoreApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        return [new SuuntoCoreView()];
    }

}

function getApp() as SuuntoCoreApp {
    return Application.getApp() as SuuntoCoreApp;
}

class SuuntoCoreView extends WatchUi.WatchFace {

    // Suunto Core inspired palette (flat colours only - safe on 64-colour MIP)
    const BG_COLOR    = 0x0D0F0D;  // near-black background
    const GHOST_COLOR = 0x121512;  // faint unlit dot-matrix grid
    const DIGIT_COLOR = 0xD8DDD0;  // pale grey-green digits
    const LIME_COLOR  = 0xBECA56;  // Suunto lime accent
    const WHITE_COLOR = 0xE2E5DE;  // near-white (date)
    const GREY_COLOR  = 0x929890;  // muted grey (complication labels)

    // 5x7 dot-matrix glyphs for digits 0-9. Each row is a 5-bit mask,
    // bit 4 = leftmost dot, bit 0 = rightmost dot.
    private var _glyphs;

    private var _wmSmall as WatchUi.BitmapResource or Null;
    private var _wmLarge as WatchUi.BitmapResource or Null;
    private var _timer as Timer.Timer;
    private var _topId as Complications.Id;
    private var _altId as Complications.Id;
    private var _baroId as Complications.Id;
    private var _hrId as Complications.Id;
    private var _lastMinute as Number = -1;
    private var _lastCompUpdate as Number = 0;

    function initialize() {
        WatchFace.initialize();
        _glyphs = [
            [0x0E,0x11,0x11,0x11,0x11,0x11,0x0E], // 0
            [0x04,0x0C,0x04,0x04,0x04,0x04,0x0E], // 1
            [0x0E,0x11,0x01,0x02,0x04,0x08,0x1F], // 2
            [0x0E,0x01,0x01,0x0E,0x01,0x01,0x0E], // 3
            [0x02,0x06,0x0A,0x12,0x1F,0x02,0x02], // 4
            [0x1F,0x10,0x1E,0x01,0x01,0x11,0x0E], // 5
            [0x06,0x08,0x10,0x1E,0x11,0x11,0x0E], // 6
            [0x1F,0x01,0x02,0x04,0x08,0x08,0x08], // 7
            [0x0E,0x11,0x11,0x0E,0x11,0x11,0x0E], // 8
            [0x0E,0x11,0x11,0x0F,0x01,0x02,0x0C]  // 9
        ];
        _topId  = new Complications.Id(Complications.COMPLICATION_TYPE_WEEKDAY_MONTHDAY);
        _altId  = new Complications.Id(Complications.COMPLICATION_TYPE_ALTITUDE);
        _baroId = new Complications.Id(Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE);
        _hrId   = new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE);
        _timer = new Timer.Timer();
    }

    function onLayout(dc as Dc) as Void {
        _wmSmall = WatchUi.loadResource(Rez.Drawables.WordmarkSmall) as WatchUi.BitmapResource;
        _wmLarge = WatchUi.loadResource(Rez.Drawables.WordmarkLarge) as WatchUi.BitmapResource;
        Complications.subscribeToUpdates(_topId);
        Complications.subscribeToUpdates(_altId);
        Complications.subscribeToUpdates(_baroId);
        Complications.subscribeToUpdates(_hrId);
        Complications.registerComplicationChangeCallback(method(:onComplicationChange));
    }

    function onShow() as Void {
        _timer.start(method(:onTimer), 1000, true);
        WatchUi.requestUpdate();
    }

    function onHide() as Void {
        _timer.stop();
    }

    // 1 Hz tick: repaint only when the minute actually changes.
    function onTimer() as Void {
        var ct = System.getClockTime();
        if (ct.min != _lastMinute) {
            WatchUi.requestUpdate();
        }
    }

    // Complication changed - throttle redraws so a live heart-rate feed can't
    // repaint the MIP every second and drain the solar battery.
    function onComplicationChange(id as Complications.Id) as Void {
        var ct = System.getClockTime();
        var now = ct.hour * 3600 + ct.min * 60 + ct.sec;
        if ((now - _lastCompUpdate >= 10) || (now < _lastCompUpdate)) {
            _lastCompUpdate = now;
            WatchUi.requestUpdate();
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var s = w;          // square face: width drives the layout
        var cx = w / 2;
        var cy = h / 2;

        dc.setColor(BG_COLOR, BG_COLOR);
        dc.clear();

        drawTopMarker(dc, cx, s);
        drawSideTicks(dc, cx, cy, s);
        drawDate(dc, cx, s);
        drawTime(dc, cx, s);
        drawComplications(dc, cx, s);
        drawWordmark(dc, cx, s);

        _lastMinute = System.getClockTime().min;
    }

    // Lime triangle at 12 o'clock (Suunto Core signature).
    function drawTopMarker(dc as Dc, cx as Number, s as Number) as Void {
        dc.setColor(LIME_COLOR, BG_COLOR);
        var my = s * 0.058;
        var mw = s / 32;
        if (mw < 9) { mw = 9; }
        var mh = s / 22;
        if (mh < 12) { mh = 12; }
        dc.fillPolygon([[cx - mw / 2, my], [cx + mw / 2, my], [cx, my + mh]]);
    }

    // Lime ticks at 3 and 9 o'clock.
    function drawSideTicks(dc as Dc, cx as Number, cy as Number, s as Number) as Void {
        dc.setColor(LIME_COLOR, BG_COLOR);
        var r = s / 2;
        var r1 = r * 0.895;
        var r2 = r * 0.855;
        var th = s / 120;
        if (th < 2) { th = 2; }
        dc.fillRectangle(cx + r2, cy - th / 2, r1 - r2, th);
        dc.fillRectangle(cx - r1, cy - th / 2, r1 - r2, th);
    }

    // Date complication centred above the clock.
    function drawDate(dc as Dc, cx as Number, s as Number) as Void {
        var comp = Complications.getComplication(_topId);
        var dateText = "--";
        if (comp != null && comp.value != null) {
            dateText = comp.value;
        }
        dc.setColor(WHITE_COLOR, BG_COLOR);
        dc.drawText(cx, s * 0.245, Graphics.FONT_SYSTEM_SMALL, dateText,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Dot-matrix HH:MM, centred slightly above the middle.
    function drawTime(dc as Dc, cx as Number, s as Number) as Void {
        var cell = Math.round(s * 0.028);
        if (cell < 4) { cell = 4; }
        var dot = cell - 2;
        var off = (cell - dot) / 2;

        var ct = System.getClockTime();
        var hhT = Math.floor(ct.hour / 10);
        var hhO = ct.hour % 10;
        var mmT = Math.floor(ct.min / 10);
        var mmO = ct.min % 10;

        // "HH:MM" = 5 glyphs (5 cells each) + colon slot (3 cells) + 4 gaps = 27 cells
        var x0 = Math.floor(cx - (27 * cell) / 2);
        var y0 = Math.floor(s * 0.45 - (7 * cell) / 2);

        drawDigit(dc, x0, y0, hhT, cell, dot, off);
        drawDigit(dc, x0 + 6 * cell, y0, hhO, cell, dot, off);
        drawColon(dc, x0 + 12 * cell, y0, cell, dot, off);
        drawDigit(dc, x0 + 16 * cell, y0, mmT, cell, dot, off);
        drawDigit(dc, x0 + 22 * cell, y0, mmO, cell, dot, off);
    }

    // One 5x7 digit: faint ghost grid + lit dots (LCD look).
    function drawDigit(dc as Dc, x as Number, y as Number, digit as Number,
                       cell as Number, dot as Number, off as Number) as Void {
        var glyph = _glyphs[digit];
        var row = 0;
        var mask = 0;
        dc.setColor(GHOST_COLOR, BG_COLOR);
        for (var r = 0; r < 7; r++) {
            for (var c = 0; c < 5; c++) {
                dc.fillRectangle(x + c * cell + off, y + r * cell + off, dot, dot);
            }
        }
        dc.setColor(DIGIT_COLOR, BG_COLOR);
        for (var r = 0; r < 7; r++) {
            row = glyph[r];
            for (var c = 0; c < 5; c++) {
                mask = 1 << (4 - c);
                if ((row & mask) != 0) {
                    dc.fillRectangle(x + c * cell + off, y + r * cell + off, dot, dot);
                }
            }
        }
    }

    // Two-dot lime colon between hours and minutes.
    function drawColon(dc as Dc, xSlot as Number, y as Number,
                       cell as Number, dot as Number, off as Number) as Void {
        dc.setColor(LIME_COLOR, BG_COLOR);
        var cx2 = xSlot + cell + off;
        dc.fillRectangle(cx2, y + 2 * cell + off, dot, dot);
        dc.fillRectangle(cx2, y + 4 * cell + off, dot, dot);
    }

    // Three complications below the clock: ALT / BARO / HR.
    function drawComplications(dc as Dc, cx as Number, s as Number) as Void {
        var valY = s * 0.655;
        var labY = s * 0.713;
        var col0 = cx - s * 0.245;
        var col2 = cx + s * 0.245;
        drawCompartment(dc, col0, valY, labY, _altId, "ALT");
        drawCompartment(dc, cx, valY, labY, _baroId, "BARO");
        drawCompartment(dc, col2, valY, labY, _hrId, "HR");
    }

    function drawCompartment(dc as Dc, x as Numeric, valY as Numeric, labY as Numeric,
                             compId as Complications.Id, label as String) as Void {
        var comp = Complications.getComplication(compId);
        var val = "--";
        if (comp != null && comp.value != null) {
            val = comp.value;
        }
        dc.setColor(DIGIT_COLOR, BG_COLOR);
        dc.drawText(x, valY, Graphics.FONT_SYSTEM_SMALL, val,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(GREY_COLOR, BG_COLOR);
        dc.drawText(x, labY, Graphics.FONT_SYSTEM_TINY, label,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Official Garmin wordmark near the bottom (small bitmap on Solar/MIP).
    function drawWordmark(dc as Dc, cx as Number, s as Number) as Void {
        var wm = _wmLarge;
        if (s <= 300) {
            wm = _wmSmall;
        }
        if (wm != null) {
            var ww = wm.getWidth();
            var wh = wm.getHeight();
            var wy = s * 0.825;
            dc.drawBitmap(Math.floor(cx - ww / 2), Math.floor(wy - wh / 2), wm);
        }
    }

}