import Toybox.Lang;
import Toybox.Math;

// The session vocabulary: modes, breath patterns, cue types, signals, the words on screen, and the
// arithmetic every mode shares. Pure data in integer milliseconds; nothing here reads a clock,
// draws or vibrates. The numeric values are stored in settings and in the resume record, so they
// never change; new entries go at the end.
module Patterns {

    // Modes, in the order UP and DOWN step through them on the start card.
    enum {
        MODE_BREATHE,   // paced breathing at the chosen pattern
        MODE_BRIEF,     // the same breath, shorter; START adds a minute
        MODE_DARK,      // black screen, one step softer, no exhale mark; START adds a minute
        MODE_MINUTE,    // six breaths of 4 in and 6 out in one minute, one step stronger
        MODE_NOTE,      // noting, no breath cue: a tap every 20 s moves through three words
        MODE_SIT        // no cues: a dot per minute and one soft tap at ten minutes
    }
    const MODE_COUNT = 6;

    // Breath patterns (the "pattern" setting): in, top-up and out, in ms. No pattern has a hold.
    enum { P_4_6, P_4_7, P_4_8, P_3_45, P_DOUBLE }
    const PATTERN_COUNT = 5;
    const IN_MS  = [4000, 4000, 4000, 3000, 2000] as Array<Number>;
    const TOP_MS = [   0,    0,    0,    0, 1000] as Array<Number>;   // second, shorter inhale
    const OUT_MS = [6000, 7000, 8000, 4500, 7000] as Array<Number>;
    const P_LIGHT = P_3_45;     // the lighter pattern DOWN steps to

    // Cue types for Brief and Dark (the "cue" setting).
    enum { CUE_BREATH, CUE_TICK }
    const TICK_PER_MIN = 60;    // fixed rate of the tick cue: one a second

    // What one segment of a session plays. DOWN starts a new segment at the next breath.
    enum { KIND_BREATH, KIND_TICK, KIND_STEP, KIND_SILENT }

    // Signals: every vibration the app can play (Haptics owns the profiles).
    enum {
        SIG_NONE,
        SIG_HELLO,      // the app opened
        SIG_TAP,        // one second of breathing in
        SIG_TOPUP,      // the second, shorter inhale of P_DOUBLE
        SIG_EXHALE,     // optional: breathing out begins
        SIG_TICK,       // one tick of the tick cue
        SIG_STEP,       // Note: the next word
        SIG_MARK,       // Sit: ten minutes
        SIG_END         // the session is over
    }
    const SIG_COUNT = 9;

    const TAP_MS = 1000;        // one tap per second of inhale
    const STEP_MS = 20000;      // Note: one word per 20 s
    const MARK_MS = 600000;     // Sit: the soft tap at ten minutes
    const MINUTE_MS = 60000;
    const EXTEND_MS = 60000;    // START adds this in Brief and Dark
    const LEN_MAX_MS = 3600000; // no session runs past an hour, Sit included

    // The words on screen. Each must be in the filter of the font it is drawn in, or it renders
    // blank: mode names, RESUME and Note's words are WordFont (A-Z and space), the card's lines are
    // LabelFont, IN and OUT are HeadFont. Nothing the app itself draws is a number (Sit's caption
    // is the user's own text).
    const NAMES = ["BREATHE", "BRIEF", "DARK", "MINUTE", "NOTE", "SIT"] as Array<String>;
    const WORDS = ["SEE", "HEAR", "FEEL"] as Array<String>;
    const WORD_RESUME = "RESUME";           // no question mark: the fonts have no such glyph
    const WORD_IN = "IN";
    const WORD_OUT = "OUT";
    const LINE_BREATH = "SMALL · QUIET · NO EFFORT";
    const LINE_NOTE = "SEE · HEAR · FEEL";
    const LINE_VIBE_OFF = "VIBRATION OFF";  // replaces the card's line while the watch's vibration is off

    function cycleMs(p as Number) as Number {
        return IN_MS[p] + TOP_MS[p] + OUT_MS[p];
    }

    // One breath's cues as flat (offset ms, signal) pairs in time order. The first is always a tap
    // at offset 0, so a breath starts on a tap.
    function breathCues(p as Number, exhale as Boolean) as Array<Number> {
        var cues = [] as Array<Number>;
        var inMs = IN_MS[p];
        for (var t = 0; t < inMs; t += TAP_MS) {
            cues.add(t);
            cues.add(SIG_TAP);
        }
        var top = TOP_MS[p];
        if (top > 0) {
            cues.add(inMs);
            cues.add(SIG_TOPUP);
        }
        if (exhale) {
            cues.add(inMs + top);
            cues.add(SIG_EXHALE);
        }
        return cues;
    }

    // Time of tick k from the segment start. Computed from k every time (never by adding a period),
    // so rounding cannot pile up.
    function tickAt(k as Number) as Number {
        return k * MINUTE_MS / TICK_PER_MIN;
    }

    // Index of the first tick at or after rel ms from the segment start.
    function tickIndex(rel as Number) as Number {
        if (rel <= 0) { return 0; }
        var k = (rel * TICK_PER_MIN + MINUTE_MS - 1) / MINUTE_MS;
        while (k > 0 && tickAt(k - 1) >= rel) { k -= 1; }
        while (tickAt(k) < rel) { k += 1; }
        return k;
    }

    // Brief and Dark: START adds a minute, and the "cue" setting may swap breath taps for the tick.
    function extendable(mode as Number) as Boolean {
        return mode == MODE_BRIEF || mode == MODE_DARK;
    }

    function takesCue(mode as Number) as Boolean {
        return mode == MODE_BRIEF || mode == MODE_DARK;
    }

    // Steps of tap strength relative to the setting: Dark one softer, Minute one stronger.
    function strengthOffset(mode as Number) as Number {
        if (mode == MODE_DARK) { return -1; }
        if (mode == MODE_MINUTE) { return 1; }
        return 0;
    }

    // The mode after (dir 1) or before (dir -1) this one, wrapping around (Prefs skips hidden ones).
    function stepMode(mode as Number, dir as Number) as Number {
        return (mode + dir + MODE_COUNT) % MODE_COUNT;
    }

    // Half-cosine ease, 0 to 1 over t = 0..1 with zero speed at both ends, so nothing snaps.
    function ease(t as Float) as Float {
        if (t <= 0.0) { return 0.0; }
        if (t >= 1.0) { return 1.0; }
        return ((1.0 - Math.cos(Math.PI * t)) / 2.0).toFloat();
    }
}
