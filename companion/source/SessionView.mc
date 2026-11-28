import FanDesign;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Lifecycle + drawing only. Everything drawn is a query to Engine at this frame's clock reading
// (Host.now()); the view never changes state. Coordinates come from Layout, tokens from Theme (the
// FanDesign barrel), the words from Patterns.
//
// Two circles organize every screen: the breath ring moves between Layout.rRest and rFull around
// the center, where the words sit, and the outer time circle (rTime) carries the time-left arc and
// Sit's minute dots, so the outer ring always means time, as on FanFace's weekly ring. Nothing
// appears or disappears in one frame: fades step through existing tokens (fade()). Dark's session
// and close draw nothing (its cards are dimmed on black), and a dimmed display draws only a sparse
// frame in ACCENT_2 on pure black.
class SessionView extends WatchUi.View {
    const TOP_SHARE = 0.667;     // a double inhale's first part fills two thirds of the ring
    const OPEN_MS = 3600000;     // "no end in sight", for something that only fades in

    private var _e as Engine;
    private var _s as Scheduler;
    private var _l as Layout?;

    // Bitmap fonts (FanDesign barrel). System fonts are placeholders until onLayout.
    private var _fWord as FontType = Graphics.FONT_LARGE;    // mode name, RESUME, Note's word
    private var _fHead as FontType = Graphics.FONT_TINY;     // IN and OUT
    private var _fLabel as FontType = Graphics.FONT_XTINY;   // the card's line, Sit's caption

    function initialize(engine as Engine, scheduler as Scheduler) {
        View.initialize();
        _e = engine;
        _s = scheduler;
    }

    function onLayout(dc as Dc) as Void {
        _l = new Layout(dc.getWidth(), dc.getHeight());
        _fWord = WatchUi.loadResource(FanDesign.Rez.Fonts.WordFont) as FontResource;
        _fHead = WatchUi.loadResource(FanDesign.Rez.Fonts.HeadFont) as FontResource;
        _fLabel = WatchUi.loadResource(FanDesign.Rez.Fonts.LabelFont) as FontResource;
    }

    function onShow() as Void {
        touch(false);
        _s.show();
    }

    function onHide() as Void {
        _s.hide();
        touch(true);
    }

    function onUpdate(dc as Dc) as Void {
        var l = _l as Layout;
        var raw = Host.now();
        var st = _e.state();
        var card = (st == Engine.ST_HELLO || st == Engine.ST_OFFER || st == Engine.ST_CARD);
        var resume = (st == Engine.ST_OFFER) || (st == Engine.ST_HELLO && _e.offering());
        var dim = _s.dim();
        var darkCard = card && ((resume ? _e.offerMode() : _e.mode()) == Patterns.MODE_DARK);
        var black = dim || darkCard || _e.isDark();
        dc.setColor(black ? Theme.AOD_BG : Theme.PAGE, black ? Theme.AOD_BG : Theme.PAGE);
        dc.clear();
        if (_e.isDark()) { return; }                 // Dark: the page stays black, the taps carry it
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        if (card) {
            var step = fadeStep(_e.cardAgeAt(raw), _e.cardLeftAt(raw));
            if (resume) {
                drawResume(dc, l, Patterns.NAMES[_e.offerMode()], black, step);
            } else {
                drawCard(dc, l, _e.mode(), black, step);
            }
        } else if (st == Engine.ST_SESSION || st == Engine.ST_CLOSE) {
            drawSession(dc, l, raw, dim);
        }
    }

    // ---- Cards: the mode name over one line, one stack centered on the screen ----

    // The start card says which mode will start; it needs no input. Sit's card is its name alone.
    // VIBRATION OFF is a state, not a caption, so it takes the accent tone.
    private function drawCard(dc as Dc, l as Layout, m as Number, dim as Boolean, step as Number) as Void {
        var line = Patterns.LINE_BREATH;
        var tone = Theme.MUTED;
        if (m == Patterns.MODE_NOTE) { line = Patterns.LINE_NOTE; }
        if (m == Patterns.MODE_SIT) { line = ""; }
        if (_e.vibeOff()) { line = Patterns.LINE_VIBE_OFF; tone = Theme.ACCENT; }
        drawStack(dc, l, Patterns.NAMES[m], line, tone, dim, step);
    }

    // The resume card: RESUME over the interrupted mode, and START's mark at 2 o'clock, where the
    // watch's own hint for that button sits, so "press START" needs no words.
    private function drawResume(dc as Dc, l as Layout, mode as String, dim as Boolean, step as Number) as Void {
        if (step < 0) { return; }
        drawStack(dc, l, Patterns.WORD_RESUME, mode, Theme.MUTED, dim, step);
        drawHint(dc, l, fade(dim ? Theme.ACCENT_2 : Theme.ACCENT, step));
    }

    private function drawStack(dc as Dc, l as Layout, name as String, line as String, lineTone as Number, dim as Boolean, step as Number) as Void {
        if (step < 0) { return; }
        dc.setColor(fade(dim ? Theme.ACCENT_2 : Theme.ACCENT, step), Graphics.COLOR_TRANSPARENT);
        if (line.length() == 0) {
            dc.drawText(l.cx, l.yBig, _fWord, name, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        dc.drawText(l.cx, l.yName, _fWord, name, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(fade(dim ? Theme.ACCENT_2 : lineTone, step), Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx, l.yLine, _fLabel, line, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawHint(dc as Dc, l as Layout, color as Number) as Void {
        dc.setPenWidth(l.hintPen);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        arcCw(dc, l.cx, l.cy, l.hintR, l.hintFrom, l.hintTo);
        dc.setPenWidth(1);
    }

    // ---- A session, and its close ----

    private function drawSession(dc as Dc, l as Layout, raw as Number, dim as Boolean) as Void {
        var closing = (_e.state() == Engine.ST_CLOSE);
        var age = closing ? _e.closeAgeAt(raw) : 0;
        var kind = _e.kind();
        if (_e.prefs().showLeft && !dim) {
            var left = _e.leftAt(raw);
            if (left >= 0.0) {
                var from = (kind == Patterns.KIND_BREATH) ? 600 : 0;   // it goes with the ring
                var s = closing ? closeStep(age, from) : fadeStep(_e.runAgeAt(raw), OPEN_MS);
                if (s >= 0) { drawTimeLeft(dc, l, left, s); }
            }
        }
        if (kind == Patterns.KIND_BREATH) {
            drawBreath(dc, l, raw, dim, closing, age);
        } else if (kind == Patterns.KIND_STEP) {
            drawNote(dc, l, raw, dim, closing, age);
        } else if (kind == Patterns.KIND_SILENT) {
            var s = _e.sessionMsAt(raw);
            if (s < 0) { s = 0; }
            var all = closing ? closeStep(age, 0) : fadeStep(_e.runAgeAt(raw), OPEN_MS);
            // The newest dot climbs to its tone over three seconds: Sit draws once a second.
            var newest = (s % Patterns.MINUTE_MS) / 1000;
            drawSit(dc, l, s / Patterns.MINUTE_MS, (newest < all) ? newest : all, all, dim, _e.prefs().caption);
        } else {
            drawTick(dc, l, raw, dim, closing, age);
        }
        // After Brief ended by itself, START adds a minute for a few seconds: its mark returns once
        // the ring has gone.
        if (closing && !dim && _e.canReopen()) {
            var h = fadeStep(age - 900, OPEN_MS);
            if (h >= 0) { drawHint(dc, l, fade(Theme.ACCENT_2, h)); }
        }
    }

    // Breathe, Brief and Minute: the ring grows with each breath in and shrinks with each breath
    // out, IN or OUT at its center. It fades in when the session starts, and out before DOWN
    // switches to Note; at the close it eases back to rest, then fades.
    private function drawBreath(dc as Dc, l as Layout, raw as Number, dim as Boolean, closing as Boolean, age as Number) as Void {
        var p = _e.pattern();
        var inMs = Patterns.IN_MS[p] + Patterns.TOP_MS[p];
        var t = _e.cycleAt(raw);
        var e = (t < 0) ? 0.0 : ringE(p, t);
        var toNote = _e.toNoteInAt(raw);
        var gone = (toNote < 0) ? OPEN_MS : toNote;
        var run = _e.runAgeAt(raw);
        if (closing) { e = e * (1.0 - Patterns.ease(age / 600.0)); }
        var step = closing ? closeStep(age, 600) : fadeStep(run, gone);
        if (step < 0) { return; }
        var color = fade(Theme.ACCENT, step);
        if (dim) {
            color = Theme.ACCENT_2;
        } else if (_e.ackAt(raw)) {
            color = Theme.ACCENT_HI;                 // a press took effect: FanFace's pressed tone
        }
        drawRing(dc, l, e, Layout.ringAmp(inMs), color);
        if (dim || t < 0 || (closing && t == 0) || !_e.prefs().showWords) { return; }
        var breathIn = (t < inMs);
        var wAge = breathIn ? t : t - inMs;
        var wLeft = breathIn ? inMs - t : Patterns.cycleMs(p) - t;
        var ws = fadeStep(least(wAge, run), least(wLeft, gone));
        if (closing) { ws = least(ws, closeStep(age, 0)); }
        if (ws < 0) { return; }
        dc.setColor(fade(Theme.MUTED, ws), Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx, l.yWord, _fHead, breathIn ? Patterns.WORD_IN : Patterns.WORD_OUT,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // How full the breath ring is, 0 (rest) .. 1 (full), t ms into a breath of pattern p, eased
    // with zero speed at every turn. A double inhale fills two thirds, then the rest.
    private function ringE(p as Number, t as Number) as Float {
        var inMs = Patterns.IN_MS[p];
        var top = Patterns.TOP_MS[p];
        if (t < inMs) {
            var e = Patterns.ease(t.toFloat() / inMs);
            return (top > 0) ? e * TOP_SHARE : e;
        }
        if (t < inMs + top) {
            return TOP_SHARE + (1.0 - TOP_SHARE) * Patterns.ease((t - inMs).toFloat() / top);
        }
        return 1.0 - Patterns.ease((t - inMs - top).toFloat() / Patterns.OUT_MS[p]);
    }

    // The tick cue paces no breath: the ring rests in the receded tone and moves 1 px a minute
    // (FanFace's always-on shift), because it stays still.
    private function drawTick(dc as Dc, l as Layout, raw as Number, dim as Boolean, closing as Boolean, age as Number) as Void {
        var step = closing ? closeStep(age, 0) : fadeStep(_e.runAgeAt(raw), OPEN_MS);
        if (step < 0) { return; }
        var min = _e.sessionMsAt(raw) / Patterns.MINUTE_MS;
        if (min < 0) { min = 0; }
        var color = (!dim && _e.ackAt(raw)) ? Theme.ACCENT_HI : fade(Theme.ACCENT_2, step);
        dc.setPenWidth(l.ringPen);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(l.cx + (min % 3) - 1, l.cy + ((min / 3) % 3) - 1, l.rRest);
        dc.setPenWidth(1);
    }

    // Note: one large muted word, SEE, HEAR and FEEL in turn, 20 s each, fading in and out around
    // its tap.
    private function drawNote(dc as Dc, l as Layout, raw as Number, dim as Boolean, closing as Boolean, age as Number) as Void {
        var w = _e.stepAt(raw);
        var rel = _e.segAgeAt(raw);
        if (w < 0 || rel < 0) { return; }
        var into = rel % Patterns.STEP_MS;
        if (closing && into == 0) { return; }       // ended on a word's end: it has already gone
        var step = fadeStep(into, Patterns.STEP_MS - into);
        if (closing) { step = least(step, closeStep(age, 0)); }
        if (step < 0) { return; }
        dc.setColor(fade(dim ? Theme.ACCENT_2 : Theme.MUTED, step), Graphics.COLOR_TRANSPARENT);
        dc.drawText(l.cx, l.yBig, _fWord, Patterns.WORDS[w], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- Drawing helpers ----

    // A 300 ms fade in three 100 ms steps, from tokens only. Steps 0..2 climb toward tone; 3 is tone.
    // Accent marks climb the blue steps, everything else the steel ones. LINE is already the
    // faintest step, so it never fades (no step may be brighter than the tone it leads to).
    static function fade(tone as Number, step as Number) as Number {
        if (step >= 3 || tone == Theme.LINE) { return tone; }
        if (tone == Theme.ACCENT || tone == Theme.ACCENT_HI) {
            return (step <= 0) ? Theme.ACCENT_DIM : ((step == 1) ? Theme.GRID : Theme.ACCENT_2);
        }
        return (step <= 0) ? Theme.LINE : ((step == 1) ? Theme.LINE_2 : Theme.GRID);
    }

    // The step of that fade for something age ms after it appeared and left ms before it goes:
    // -1 (not drawn) outside that span, 3 (the tone) once 300 ms from both ends.
    private function fadeStep(age as Number, left as Number) as Number {
        var t = (age < left) ? age : left;
        if (t < 0) { return -1; }
        return (t >= 300) ? 3 : t / 100;
    }

    // The same fade run backwards from `from` ms into the close: the tone until then, gone 300 ms
    // later.
    private function closeStep(age as Number, from as Number) as Number {
        return (age < from) ? 3 : 2 - (age - from) / 100;
    }

    private function least(a as Number, b as Number) as Number {
        return (a < b) ? a : b;
    }

    private function drawRing(dc as Dc, l as Layout, e as Float, amp as Float, color as Number) as Void {
        dc.setPenWidth(l.ringPen);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(l.cx, l.cy, l.ringR(e, amp));
        dc.setPenWidth(1);
    }

    // Time left: from "now" clockwise round to 12 o'clock, so the gap opens behind a minute hand.
    private function drawTimeLeft(dc as Dc, l as Layout, left as Float, step as Number) as Void {
        var from = (360.0 * (1.0 - left)).toNumber();
        dc.setPenWidth(l.timePen);
        dc.setColor(fade(Theme.GRID, step), Graphics.COLOR_TRANSPARENT);
        arcCw(dc, l.cx, l.cy, l.rTime, from, 360);
        dc.setPenWidth(1);
    }

    // Sit: a faint track with one dot per whole minute, clockwise from 12 like a minute hand. The
    // newest dot fades in on its own step. The whole dial moves 1 px each minute (FanFace's
    // always-on shift), since it stays still for long.
    private function drawSit(dc as Dc, l as Layout, minutes as Number, newest as Number, all as Number, dim as Boolean, caption as String) as Void {
        if (all < 0) { return; }
        var x0 = l.cx + (minutes % 3) - 1;
        var y0 = l.cy + ((minutes / 3) % 3) - 1;
        if (!dim) {
            dc.setPenWidth(l.timePen);
            dc.setColor(Theme.LINE, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(x0, y0, l.rTime);
            dc.setPenWidth(1);
        }
        var tone = dim ? Theme.ACCENT_2 : Theme.MUTED;
        var n = (minutes < 60) ? minutes : 60;
        for (var i = 1; i <= n; i++) {
            dc.setColor(fade(tone, (i == minutes) ? newest : all), Graphics.COLOR_TRANSPARENT);
            var t = Math.toRadians(90 - i * l.dotStep);
            dc.fillCircle(x0 + l.rTime * Math.cos(t), y0 - l.rTime * Math.sin(t), l.dotR);
        }
        if (dim || caption.length() == 0) { return; }
        var lines = captionLines(dc, caption, l.capW, l.capMax);
        var dy = y0 - l.cy;
        dc.setColor(fade(Theme.MUTED, all), Graphics.COLOR_TRANSPARENT);
        if (lines.size() == 1) {
            dc.drawText(x0, l.yCap + dy, _fLabel, lines[0], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            dc.drawText(x0, l.yCap1 + dy, _fLabel, lines[0], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(x0, l.yCap2 + dy, _fLabel, lines[1], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Two lines at most, broken at the space nearest the middle; a middle dot at the break is dropped.
    // A line still wider than hardW (one long word, or a lopsided break) is cut to fit.
    private function captionLines(dc as Dc, s as String, maxW as Number, hardW as Number) as Array<String> {
        if (dc.getTextWidthInPixels(s, _fLabel) <= maxW) { return [s] as Array<String>; }
        var chars = s.toCharArray();
        var best = -1;
        var bestD = 0;
        for (var i = 1; i < chars.size() - 1; i++) {
            if (chars[i] == ' ') {
                var d = dc.getTextWidthInPixels(s.substring(0, i) as String, _fLabel)
                      - dc.getTextWidthInPixels(s.substring(i + 1, s.length()) as String, _fLabel);
                if (d < 0) { d = -d; }
                if (best < 0 || d < bestD) { best = i; bestD = d; }
            }
        }
        if (best < 0) { return [fit(dc, s, hardW)] as Array<String>; }
        return [fit(dc, trimDot(s.substring(0, best) as String), hardW),
                fit(dc, trimDot(s.substring(best + 1, s.length()) as String), hardW)] as Array<String>;
    }

    // The longest start of s no wider than maxW.
    private function fit(dc as Dc, s as String, maxW as Number) as String {
        var n = s.length();
        while (n > 1 && dc.getTextWidthInPixels(s.substring(0, n) as String, _fLabel) > maxW) { n -= 1; }
        return s.substring(0, n) as String;
    }

    private function trimDot(s as String) as String {
        var n = s.length();
        if (n >= 2 && " ·".equals(s.substring(n - 2, n))) { return s.substring(0, n - 2) as String; }
        if (n >= 2 && "· ".equals(s.substring(0, 2))) { return s.substring(2, n) as String; }
        return s;
    }

    // An arc from c1 to c2 in degrees clockwise from 12 o'clock, in the current color and pen.
    // Nothing under 1 deg: drawArc draws a full circle when its start and end angles are equal,
    // which is also how a full 0..360 span comes out whole.
    private function arcCw(dc as Dc, x as Number, y as Number, r as Number, c1 as Number, c2 as Number) as Void {
        if (c2 - c1 < 1) { return; }
        dc.drawArc(x, y, r, Graphics.ARC_CLOCKWISE, wrap(90 - c1), wrap(90 - c2));
    }

    private function wrap(deg as Number) as Number {
        return ((deg % 360) + 360) % 360;
    }

    // Touches do nothing: switch touch off while the view is shown (API 5.2), and back on when it
    // is covered, so a pushed menu or anything the system shows works as usual. CompanionApp.onStop
    // switches it back on as well, in case an exit path skips onHide.
    static function touch(on as Boolean) as Void {
        if (WatchUi has :configureTouchEvents) {
            try {
                WatchUi.configureTouchEvents({ :enabled => on });
            } catch (e) {
            }
        }
    }
}
