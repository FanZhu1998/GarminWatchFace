import FanDesign;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Lifecycle + drawing only. Data lives in Metrics, coordinates in Layout, tokens in Theme
// (shared through the FanDesign barrel).
class FanFaceView extends WatchUi.WatchFace {
    private var _m as Metrics;
    private var _l as Layout?;
    private var _lowPower as Boolean = false;
    private var _burnIn as Boolean = false;
    private var _showSeconds as Boolean = false;
    private var _quiet as Boolean = true;          // quiet mode: steps for heart rate, calm verdicts
    private var _verdicts as Number = Fmt.VERDICTS_WORDS;   // how verdicts show (Fmt.VERDICTS_*)
    private var _pressedCell as Number = -1;

    // Bitmap fonts (FanDesign barrel). System fonts are placeholders until onLayout.
    private var _fTime as FontType = Graphics.FONT_NUMBER_HOT;   // time
    private var _fValue as FontType = Graphics.FONT_MEDIUM;           // rail values
    private var _fSec as FontType = Graphics.FONT_SMALL;              // seconds
    private var _fHead as FontType = Graphics.FONT_TINY;            // coach line
    private var _fEyebrow as FontType = Graphics.FONT_TINY;         // date: letterspaced small caps
    private var _fLabel as FontType = Graphics.FONT_XTINY;           // rail labels, footer, battery row

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _burnIn = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        readSettings();
        _m = new Metrics(_quiet);   // in quiet mode heart rate is never subscribed, not merely hidden
    }

    // App settings changed (FanFaceApp.onSettingsChanged).
    function reloadSettings() as Void {
        readSettings();
        _m.setQuiet(_quiet);
    }

    private function readSettings() as Void {
        _showSeconds = flag("showSeconds", false);
        _quiet = flag("quietMode", true);
        // quietStyle: 0 Words (no verdict color, plan words), 1 Soft (lows muted, good news green)
        var soft = (number("quietStyle", 0) == 1);
        _verdicts = _quiet ? (soft ? Fmt.VERDICTS_SOFT : Fmt.VERDICTS_WORDS) : Fmt.VERDICTS_COLOR;
    }

    private function flag(key as String, dflt as Boolean) as Boolean {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
        }
        return (v instanceof Boolean) ? (v as Boolean) : dflt;
    }

    private function number(key as String, dflt as Number) as Number {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
        }
        return (v instanceof Number) ? (v as Number) : dflt;
    }

    function onLayout(dc as Dc) as Void {
        _l = new Layout(dc.getWidth(), dc.getHeight());
        _fTime = WatchUi.loadResource(FanDesign.Rez.Fonts.TimeFont) as FontResource;
        _fValue     = WatchUi.loadResource(FanDesign.Rez.Fonts.ValueFont)   as FontResource;
        _fSec       = WatchUi.loadResource(FanDesign.Rez.Fonts.SecFont)      as FontResource;
        _fHead    = WatchUi.loadResource(FanDesign.Rez.Fonts.HeadFont)      as FontResource;
        _fEyebrow = WatchUi.loadResource(FanDesign.Rez.Fonts.EyebrowFont)   as FontResource;
        _fLabel    = WatchUi.loadResource(FanDesign.Rez.Fonts.LabelFont)      as FontResource;
    }

    function onShow() as Void {
        _m.refreshOnWake();
    }

    function onEnterSleep() as Void {
        _lowPower = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _lowPower = false;
        _m.refreshOnWake();
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var l = _l as Layout;
        var clock = System.getClockTime();
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }

        if (_lowPower && _burnIn) {
            dc.setColor(Theme.AOD_BG, Theme.AOD_BG);
            dc.clear();
            drawAod(dc, l, clock);
            return;
        }

        dc.setColor(Theme.PAGE, Theme.PAGE);
        dc.clear();
        _m.refreshSlow(clock.min);
        sample();
        drawRing(dc, l);
        drawDate(dc, l);
        drawTime(dc, l, clock);
        drawCoachLine(dc, l);
        drawRail(dc, l);
        drawFooter(dc, l);
        _pressedCell = -1;
    }

    // Tap on a rail cell -> open the native glance for that metric (Phase 5). In quiet mode the left
    // (steps) cell hands off to the Anchor companion app instead of a heart-rate glance, and does
    // nothing while Anchor is not installed.
    function onFaceTap(x as Number, y as Number) as Boolean {
        var l = _l;
        if (l == null) { return false; }
        var cell = l.cellAt(x, y);
        if (cell < 0) { return false; }
        var anchor = null as Complications.Id?;
        if (cell == 0 && _quiet) {
            anchor = _m.anchorId();
            if (anchor == null) { return false; }
        }
        _pressedCell = cell;
        WatchUi.requestUpdate();
        if (anchor != null) { return _m.launch(anchor); }
        var type = Complications.COMPLICATION_TYPE_CALORIES;
        if (cell == 0) { type = Complications.COMPLICATION_TYPE_HEART_RATE; }
        if (cell == 1) { type = Complications.COMPLICATION_TYPE_BODY_BATTERY; }
        return _m.open(type);
    }

    // README preview builds (tools/preview/preview.jungle) draw fixed sample readings instead of live
    // ones. Normal builds exclude :preview, so on the watch this is an empty call.
    (:preview) private function sample() as Void { PreviewData.apply(_m, _quiet); }
    (:live) private function sample() as Void { }

    // ---- Always-on: Light digits only, receded tone, black canvas, micro-shifted 1 px/min ----
    private function drawAod(dc as Dc, l as Layout, c as System.ClockTime) as Void {
        var dx = (c.min % 3) - 1;
        var dy = ((c.min / 3) % 3) - 1;
        dc.setColor(Theme.ACCENT_2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx + dx, l.cy + dy, _fTime, Fmt.time(c),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- Ring: weekly intensity minutes vs goal, ACCENT on LINE track, full ring in ACCENT_HI ----
    // One hue in three steps of brightness (track -> filling -> done). A met goal is a state, not a
    // verdict about you, so the ring lights up rather than turning bull-green, in both modes.
    // While the week fills, two marks make the ring a dial: a bead at the tip of the progress, and a
    // notch at "now" in the week. The notch always takes the opposite tone of the ring beneath it:
    // a slice of bare track cut out of the lit arc when you are ahead, a MUTED tick on the bare
    // track when you are behind. So "now" reads the same either way; it marks where the week is,
    // not how you are doing.
    private function drawRing(dc as Dc, l as Layout) as Void {
        var pct = -1.0;                                  // no goal to measure against: track only
        var goal = _m.intensityGoal;
        var done = _m.intensityMin;
        if (done != null && goal != null && goal > 0) {
            pct = done.toFloat() / goal;
        }
        dc.setPenWidth(l.ringPen);
        dc.setColor(Theme.LINE, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(l.cx, l.cy, l.r);
        if (pct >= 1.0) {
            dc.setColor(Theme.ACCENT_HI, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(l.cx, l.cy, l.r);
        } else if (pct >= 0.0) {
            // Angles below are degrees clockwise from 12 o'clock: the week's progress and "now".
            var lit = 0;
            if (pct > 0.0) {
                lit = (360.0 * pct).toNumber();
                if (lit < 1) { lit = 1; }                // any progress shows (a goal over 360 min)
            }
            var now = (360.0 * _m.weekFrac).toNumber();
            var d = l.notchDeg;
            if (now < lit) {
                dc.setColor(Theme.ACCENT, Graphics.COLOR_TRANSPARENT);
                arcCw(dc, l, 0, now - d);                // ahead: the notch is bare track between
                arcCw(dc, l, now + d, lit);              // the two halves of the lit arc
            } else {
                dc.setColor(Theme.MUTED, Graphics.COLOR_TRANSPARENT);
                arcCw(dc, l, now - d, now + d);          // behind: a tick on the bare track, drawn
                dc.setColor(Theme.ACCENT, Graphics.COLOR_TRANSPARENT);
                arcCw(dc, l, 0, lit);                    // first so the lit arc stays whole over it
            }
            if (lit > 0) {
                var t = Math.toRadians(90 - lit);
                dc.setColor(Theme.ACCENT, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(l.cx + l.r * Math.cos(t), l.cy - l.r * Math.sin(t), l.beadR);
            }
        }
        dc.setPenWidth(1);
    }

    // The ring from c1 to c2, in degrees clockwise from 12 o'clock, in the current color. Nothing
    // under 1 deg: drawArc draws a full circle when its start and end angles are equal.
    private function arcCw(dc as Dc, l as Layout, c1 as Number, c2 as Number) as Void {
        if (c2 - c1 < 1) { return; }
        dc.drawArc(l.cx, l.cy, l.r, Graphics.ARC_CLOCKWISE, wrap(90 - c1), wrap(90 - c2));
    }

    // Degrees into 0..359, the range drawArc's angles are given in.
    private function wrap(deg as Number) as Number {
        return ((deg % 360) + 360) % 360;
    }

    // ---- Date eyebrow, letterspaced like the site's eyebrows (EyebrowFont) ----
    private function drawDate(dc as Dc, l as Layout) as Void {
        var g = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var s = (g.day_of_week as String).toUpper() + " · " + (g.month as String).toUpper() + " " + g.day;
        dc.setColor(Theme.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx, l.yDate, _fEyebrow, s, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- Time: DIN 1451 (D-DIN Regular), hours and minutes in one weight. ----
    // The time and seconds fonts are digits-only with no descender, so aligning bottoms aligns baselines.
    private function drawTime(dc as Dc, l as Layout, c as System.ClockTime) as Void {
        var hh = Fmt.hours(c) + ":";
        var mm = c.min.format("%02d");
        var wH = dc.getTextWidthInPixels(hh, _fTime);
        var wM = dc.getTextWidthInPixels(mm, _fTime);
        var hT = dc.getFontHeight(_fTime);
        var x0 = l.cx - (wH + wM) / 2;
        var yTop = l.yTime - hT / 2;

        dc.setColor(Theme.INK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, yTop, _fTime, hh + mm, Graphics.TEXT_JUSTIFY_LEFT);

        if (_showSeconds && !_lowPower) {
            // vertically centered against the time so the small numeral reads as an integrated unit,
            // not a superscript sunk to the lower-right
            dc.setColor(Theme.ACCENT_2, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x0 + wH + wM + l.secGap, l.yTime, _fSec, c.sec.format("%02d"),
                        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---- Coach line "PRODUCTIVE · REC 18H": header sitting just above the stats panel ----
    // In quiet mode's Words style a negative status reads as its plan ("EASE OFF · REC 41H").
    private function drawCoachLine(dc as Dc, l as Layout) as Void {
        var status = (_m.trainingStatus != null) ? (_m.trainingStatus as String).toUpper() : "--";
        var recMin = _m.recoveryMin;
        var recReady = (recMin != null && recMin <= 0);
        var rec = "--";
        if (recMin != null) {
            rec = recReady ? "READY" : Fmt.hoursUp(recMin).toString() + "H";
        }

        var parts  = [Fmt.statusWord(status, _verdicts), " · REC ", rec] as Array<String>;
        var colors = [Fmt.statusColor(status, _verdicts), Theme.MUTED,
                      recReady ? Fmt.readyColor(_verdicts) : Theme.MUTED] as Array<Number>;
        var total = 0;
        for (var i = 0; i < parts.size(); i++) {
            total += dc.getTextWidthInPixels(parts[i], _fHead);
        }
        var x = l.cx - total / 2;
        for (var i = 0; i < parts.size(); i++) {
            dc.setColor(colors[i], Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, l.yCoach, _fHead, parts[i], Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            x += dc.getTextWidthInPixels(parts[i], _fHead);
        }
    }

    // ---- Stats panel: value over label in three cells, framed by visible 2 px GRID rules. ----
    // The top rule also underlines the coach line, so the lower third reads as one crisp block.
    private function drawRail(dc as Dc, l as Layout) as Void {
        dc.setColor(Theme.GRID, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(l.railPen);
        dc.drawLine(l.railX0, l.railTop,    l.railX1, l.railTop);
        dc.drawLine(l.railX0, l.railBottom, l.railX1, l.railBottom);
        // verticals inset a few px from the rules so the corners read as a drawn frame, not a box
        var inset = (l.h * 0.012).toNumber();
        dc.drawLine(l.railV0, l.railTop + inset, l.railV0, l.railBottom - inset);
        dc.drawLine(l.railV1, l.railTop + inset, l.railV1, l.railBottom - inset);
        dc.setPenWidth(1);

        // Left cell: live heart rate in the training view; in quiet mode, steps (842, 6.4K, 12K),
        // because heart rate is the most restless value on the face.
        if (_quiet) {
            cell(dc, l, 0, "STEPS", Fmt.thousands(_m.steps), Theme.ACCENT);
        } else {
            cell(dc, l, 0, "HR",    Fmt.num(_m.hr),          Theme.ACCENT);
        }
        cell(dc, l, 1, "BODY", Fmt.num(_m.bodyBattery), Fmt.bbColor(_m.bodyBattery, _verdicts));
        cell(dc, l, 2, "CAL",  Fmt.kcal(_m.calories),   Theme.ACCENT);
    }

    private function cell(dc as Dc, l as Layout, i as Number, label as String, value as String, color as Number) as Void {
        var x = l.xCells[i];
        dc.setColor((i == _pressedCell) ? Theme.ACCENT_HI : color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, l.yValue, _fValue, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Theme.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, l.yLabel, _fLabel, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- Footer: VO2 / 5K, then the timeline "now" dot + battery + notifications, centered as a group ----
    private function drawFooter(dc as Dc, l as Layout) as Void {
        var s = "VO2 " + Fmt.num(_m.vo2Run) + " · 5K " + Fmt.mmss(_m.pred5kSec);
        dc.setColor(Theme.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx, l.yFooter, _fLabel, s, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var b = _m.batteryPct.toString() + "%";
        if (_m.notifications > 0) {
            b += " · " + _m.notifications.toString();
        }
        var wB = dc.getTextWidthInPixels(b, _fLabel);
        var x0 = l.cx - (l.dotSize + l.dotGap + wB) / 2;
        var dotX = x0 + l.dotSize / 2;

        // .tl__item--now: filled ACCENT dot with ACCENT_DIM halo when the phone is linked; hollow ring when not
        if (_m.phoneConnected) {
            dc.setColor(Theme.ACCENT_DIM, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(dotX, l.yBattery, l.dotSize / 2);
            dc.setColor(Theme.ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(dotX, l.yBattery, l.dotSize / 4);
        } else {
            dc.setColor(Theme.ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(dotX, l.yBattery, l.dotSize / 4);
        }
        dc.setColor((_m.batteryPct <= 15) ? Theme.BEAR : Theme.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + l.dotSize + l.dotGap, l.yBattery, _fLabel, b, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
