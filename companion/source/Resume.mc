import Toybox.Application;
import Toybox.Lang;

// The interrupted-session record: its format, when it may be offered, and its storage (one value
// under KEY, through Host). Engine decides when to write it; nothing here throws. Storage.setValue
// writes to disk at once, so the record outlives an app that is stopped without onStop.
//
// Fields (all Number, exhale Boolean; times in ms of session time unless noted):
//   v         RECORD_VERSION
//   at        seconds since 1970 UTC when written
//   origin    Patterns.MODE_* the session started in
//   pattern   the session's own breath pattern (P_4_6 for Minute)
//   cue       Patterns.CUE_*
//   exhale    the exhale mark plays
//   strength  Haptics.SOFT / NORMAL / STRONG, already moved by the mode's offset
//   length    set length, START minutes included
//   rung      the DOWN step playing (or asked for)
//   seg       where that step's segment starts
//   point     where a resumed session picks up: the start of the breath (or word) in progress
module Resume {
    const KEY = "session";
    const RECORD_VERSION = 1;
    const WINDOW_S = 120;          // an older record is not offered
    const MIN_LEFT_MS = 15000;     // nor one with less than this left

    typedef Record as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>;

    // The stored record if it may be offered now (wall: seconds since 1970 UTC); otherwise null.
    function offer(wall as Number) as Record? {
        var rec = load();
        if (rec == null) { return null; }
        var age = wall - num(rec, "at");
        var len = num(rec, "length");
        var seg = num(rec, "seg");
        var point = num(rec, "point");
        if (num(rec, "v") != RECORD_VERSION || age < 0 || age > WINDOW_S
                || !within(num(rec, "origin"), 0, Patterns.MODE_COUNT - 1)
                || !within(num(rec, "pattern"), 0, Patterns.PATTERN_COUNT - 1)
                || !within(num(rec, "cue"), Patterns.CUE_BREATH, Patterns.CUE_TICK)
                || !within(num(rec, "strength"), Haptics.SOFT, Haptics.STRONG)
                || !within(num(rec, "rung"), 0, 2)
                || len <= 0 || len > Patterns.LEN_MAX_MS || seg < 0 || point < seg
                || len - point < MIN_LEFT_MS || !(rec["exhale"] instanceof Boolean)) {
            clear();
            return null;
        }
        return rec;
    }

    // A Number field, or -1 when missing or of another type.
    function num(rec as Record, key as String) as Number {
        var v = rec[key];
        return (v instanceof Number) ? (v as Number) : -1;
    }

    function within(v as Number, lo as Number, hi as Number) as Boolean {
        return v >= lo && v <= hi;
    }

    function save(rec as Record) as Void {
        Host.store(KEY, rec);
    }

    function load() as Record? {
        var v = Host.load(KEY);
        return (v instanceof Dictionary) ? (v as Record) : null;
    }

    function clear() as Void {
        Host.remove(KEY);
    }
}
