import Toybox.Attention;
import Toybox.Lang;
import Toybox.Test;

// Unit tests for the pure timeline (simulator only: build with --unit-test, run with monkeydo /t).
// A synthetic clock steps through a session; FakeHaptics records every call instead of vibrating.
(:test)
class FakeHaptics extends Haptics {
    public var calls as Array<Number> = [] as Array<Number>;   // flat (app ms, segments) pairs
    private var _now as Number = 0;

    function initialize() {
        Haptics.initialize(Haptics.SCALE_DUTY);
    }

    function play(sig as Number, now as Number) as Boolean {
        _now = now;
        return Haptics.play(sig, now);
    }

    protected function buzz(p as Array<Attention.VibeProfile>) as Boolean {
        calls.add(_now);
        calls.add(p.size());
        return true;
    }
}

(:test)
module EngineTest {
    // Settings with known values, whatever the simulator has stored for the app.
    function fixed() as Prefs {
        var p = new Prefs();
        p.mode = Patterns.MODE_BREATHE;
        p.modesShown = 0;
        p.pattern = Patterns.P_4_6;
        p.cue = Patterns.CUE_BREATH;
        p.lenBreathe = 5;
        p.lenBrief = 3;
        p.strength = Haptics.NORMAL;
        p.exhaleTaps = false;
        return p;
    }

    // Runs the engine from launch to `untilMs` with pumps every `stepMs`, pressing `keys` (flat
    // (app ms, input) pairs) on the way. raw0 places the raw clock (e.g. just below a rollover).
    function runFor(e as Engine, raw0 as Number, untilMs as Number, stepMs as Number, keys as Array<Number>) as Void {
        e.show(raw0);
        var k = 0;
        for (var t = 0; t <= untilMs; t += stepMs) {
            while (k + 1 < keys.size() && keys[k] <= t) {
                e.press(keys[k + 1], raw0 + keys[k]);
                k += 2;
            }
            e.pump(raw0 + t, 0);
            if (e.state() == Engine.ST_EXIT) { return; }
        }
    }

    (:test)
    function breathSession(logger as Test.Logger) as Boolean {
        var h = new FakeHaptics();
        var e = new Engine(fixed(), h, null);
        runFor(e, 0, 400000, 10, [] as Array<Number>);
        // hello + 30 breaths x 4 taps + the end taps
        logger.debug("calls " + (h.calls.size() / 2));
        return h.calls.size() / 2 == 1 + 120 + 1 && e.state() == Engine.ST_EXIT;
    }

    (:test)
    function rollover(logger as Test.Logger) as Boolean {
        var h = new FakeHaptics();
        var e = new Engine(fixed(), h, null);
        runFor(e, 0x7FFFFFFF - 150000, 400000, 10, [] as Array<Number>);
        return h.calls.size() / 2 == 1 + 120 + 1;
    }

    (:test)
    function noOverlap(logger as Test.Logger) as Boolean {
        var h = new FakeHaptics();
        var e = new Engine(fixed(), h, null);
        // BACK 47 ms into the first tap (3003 to 3123, free at 3163): the end taps must wait for it
        runFor(e, 0, 30000, 7, [3050, Engine.IN_BACK] as Array<Number>);
        if (h.calls.size() != 6) { return false; }   // the hello, that tap and the end taps
        for (var i = 2; i + 1 < h.calls.size(); i += 2) {
            if (h.calls[i] - h.calls[i - 2] < 160) { return false; }   // a tap is 120 ms + 40 ms guard
        }
        return true;
    }

    (:test)
    function tickGrid(logger as Test.Logger) as Boolean {
        var p = fixed();
        p.mode = Patterns.MODE_BRIEF;
        p.cue = Patterns.CUE_TICK;
        var h = new FakeHaptics();
        var e = new Engine(p, h, null);
        runFor(e, 0, 200000, 10, [] as Array<Number>);
        // hello + one tick a second for three minutes + the end taps
        logger.debug("calls " + (h.calls.size() / 2));
        return h.calls.size() / 2 == 1 + 180 + 1;
    }

    (:test)
    function downToNote(logger as Test.Logger) as Boolean {
        var e = new Engine(fixed(), new FakeHaptics(), null);
        // two DOWN presses in the first breath: Note from the second breath (session 10 s)
        runFor(e, 0, 15000, 10, [3500, Engine.IN_DOWN, 3600, Engine.IN_DOWN] as Array<Number>);
        // the session started at 3 s, so Note began at app 13 s and is 2 s old at 15 s
        return e.kind() == Patterns.KIND_STEP && e.mode() == Patterns.MODE_NOTE && e.segAgeAt(15000) == 2000;
    }

    (:test)
    function modesShown(logger as Test.Logger) as Boolean {
        var p = fixed();
        p.modesShown = 1;
        return p.stepMode(Patterns.MODE_BREATHE, 1) == Patterns.MODE_SIT
            && p.stepMode(Patterns.MODE_SIT, 1) == Patterns.MODE_BREATHE
            && p.stepMode(Patterns.MODE_BREATHE, -1) == Patterns.MODE_SIT
            && !p.shows(Patterns.MODE_NOTE);
    }

    // A record as the engine writes it: a 5-minute session at 4 in, 6 out, stopped 2 min in.
    function record(origin as Number) as Resume.Record {
        return {
            "v" => Resume.RECORD_VERSION, "at" => 0, "origin" => origin, "pattern" => Patterns.P_4_6,
            "cue" => Patterns.CUE_BREATH, "exhale" => false, "strength" => Haptics.NORMAL,
            "length" => 300000, "rung" => 0, "seg" => 0, "point" => 120000
        } as Resume.Record;
    }

    (:test)
    function resumeOffer(logger as Test.Logger) as Boolean {
        var h = new FakeHaptics();
        var e = new Engine(fixed(), h, record(Patterns.MODE_BREATHE));
        // START on the RESUME card at 2 s: 1 s of quiet, then the stopped breath from its first tap
        runFor(e, 0, 3500, 10, [2000, Engine.IN_START] as Array<Number>);
        return e.state() == Engine.ST_SESSION && h.calls.size() == 4 && h.calls[2] == 3000;
    }

    (:test)
    function offerLapses(logger as Test.Logger) as Boolean {
        var e = new Engine(fixed(), new FakeHaptics(), record(Patterns.MODE_DARK));
        // no answer: RESUME until 6 s, then the start card in Dark, then a fresh Dark session at 8 s
        runFor(e, 0, 8500, 10, [] as Array<Number>);
        // fresh: half a second old at 8.5 s (a resumed session would be two minutes in)
        return e.state() == Engine.ST_SESSION && e.isDark() && !e.offering() && e.sessionMsAt(8500) == 500;
    }

    (:test)
    function extendBrief(logger as Test.Logger) as Boolean {
        var p = fixed();
        p.mode = Patterns.MODE_BRIEF;
        var h = new FakeHaptics();
        var e = new Engine(p, h, null);
        // START 10 s into a 3-minute Brief adds a minute: hello + 24 breaths x 4 taps + the end taps
        runFor(e, 0, 300000, 10, [13000, Engine.IN_START] as Array<Number>);
        return h.calls.size() / 2 == 1 + 96 + 1 && e.state() == Engine.ST_EXIT;
    }

    (:test)
    function downAfterEarlyTap(logger as Test.Logger) as Boolean {
        var h = new FakeHaptics();
        var e = new Engine(fixed(), h, null);
        e.show(0);
        for (var t = 0; t <= 12980; t += 10) { e.pump(t, 0); }
        e.pump(12990, 20);                  // the cue timer plays the second breath's first tap early
        e.press(Engine.IN_DOWN, 12995);     // DOWN just after it: the lighter pattern from the third
        for (var u = 13000; u <= 14500; u += 10) { e.pump(u, 0); }
        // that tap plays once: the next call is the same breath's second tap, at session 11 s
        var n = h.calls.size();
        var once = h.calls[n - 4] == 12990 && h.calls[n - 2] == 14000 && e.pattern() == Patterns.P_4_6;
        // and DOWN still counts: the lighter pattern starts with the third breath (session 20 s, app 23 s)
        for (var w = 14510; w <= 23500; w += 10) { e.pump(w, 0); }
        return once && e.pattern() == Patterns.P_3_45 && e.segAgeAt(23500) == 500;
    }

    (:test)
    function resumeStep(logger as Test.Logger) as Boolean {
        var e = new Engine(fixed(), new FakeHaptics(), record(Patterns.MODE_DARK));
        // DOWN on RESUME · DARK steps from Dark, the mode on the card: Minute, not Brief
        runFor(e, 0, 2500, 10, [2000, Engine.IN_DOWN] as Array<Number>);
        return e.state() == Engine.ST_CARD && e.mode() == Patterns.MODE_MINUTE && !e.offering();
    }

    (:test)
    function upWaits(logger as Test.Logger) as Boolean {
        var e = new Engine(fixed(), new FakeHaptics(), null);
        // UP goes down 2.5 s in, half a second before the session would start: the card waits 2 s
        // for a hold to reach the menu, so the session starts at 4.5 s instead of 3 s
        e.show(0);
        var waited = false;
        for (var t = 0; t <= 4600; t += 10) {
            if (t == 2500) { e.upDown(t); }
            e.pump(t, 0);
            if (t == 4400) { waited = (e.state() == Engine.ST_CARD); }
        }
        return waited && e.state() == Engine.ST_SESSION;
    }

    (:test)
    function resumeHiddenRung(logger as Test.Logger) as Boolean {
        var p = fixed();
        p.modesShown = 1;                       // Note hidden since the session stepped to it
        var r = record(Patterns.MODE_BREATHE);
        r["rung"] = 2;                          // it was in Note, from 100 s
        r["seg"] = 100000;
        var h = new FakeHaptics();
        var e = new Engine(p, h, r);
        // START at 2 s: the lighter breath from the resume point (120 s), its first tap at 3 s
        runFor(e, 0, 3500, 10, [2000, Engine.IN_START] as Array<Number>);
        return e.pattern() == Patterns.P_3_45 && e.segAgeAt(3500) == 500 && h.calls.size() == 4 && h.calls[2] == 3000;
    }

    (:test)
    function offerWithdrawn(logger as Test.Logger) as Boolean {
        var e = new Engine(fixed(), new FakeHaptics(), record(Patterns.MODE_DARK));
        runFor(e, 0, 2000, 10, [] as Array<Number>);     // RESUME · DARK on screen
        var p = fixed();
        p.modesShown = 1;                                 // Dark no longer shown
        e.setPrefs(p, 2000);
        return e.state() == Engine.ST_CARD && !e.offering() && e.mode() == Patterns.MODE_BREATHE;
    }
}
