import Toybox.Application;
import Toybox.Lang;

// A snapshot of the app settings, read at launch and again when they change. A running session
// keeps the timing and taps it started with; the display settings (showWords, showLeft, caption)
// apply at once, and everything else from the next start card. Every read falls back to the
// default for a missing key or a wrong type (a stale build, a sideload) and every number is
// clamped to its range, so nothing downstream checks again.
class Prefs {
    const CAPTION_MAX = 32;
    // The caption font's characters (LabelFont's filter in the FanDesign barrel), capitals only.
    const CAPTION_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.%-·— ";

    public var mode as Number;          // Patterns.MODE_*: the mode on the start card at launch
    public var modesShown as Number;    // 0 all six, 1 Breathe and Sit only
    public var pattern as Number;       // Patterns.P_*
    public var cue as Number;           // Patterns.CUE_*: the cue in Brief and Dark
    public var lenBreathe as Number;    // minutes
    public var lenBrief as Number;
    public var lenDark as Number;
    public var lenNote as Number;
    public var strength as Number;      // Haptics.SOFT / NORMAL / STRONG
    public var exhaleTaps as Boolean;   // the optional exhale mark (never in Dark)
    public var showWords as Boolean;    // IN and OUT (never in Dark)
    public var showLeft as Boolean;     // the time-left arc
    public var caption as String;       // Sit's optional line, in capitals the font has
    public var tapScale as Number;      // hidden: Haptics.SCALE_DUTY or SCALE_LENGTH

    function initialize() {
        modesShown = number("modesShown", 0, 0, 1);
        mode = number("mode", Patterns.MODE_BREATHE, 0, Patterns.MODE_COUNT - 1);
        pattern = number("pattern", Patterns.P_4_6, 0, Patterns.PATTERN_COUNT - 1);
        cue = number("cue", Patterns.CUE_BREATH, Patterns.CUE_BREATH, Patterns.CUE_TICK);
        lenBreathe = number("lenBreathe", 5, 1, 60);
        lenBrief = number("lenBrief", 3, 1, 60);
        lenDark = number("lenDark", 10, 1, 60);
        lenNote = number("lenNote", 2, 1, 60);
        strength = number("strength", Haptics.NORMAL, Haptics.SOFT, Haptics.STRONG);
        exhaleTaps = flag("exhaleTaps", false);
        showWords = flag("showWords", true);
        showLeft = flag("showLeft", false);
        caption = clean(text("caption", ""));
        tapScale = number("tapScale", Haptics.SCALE_DUTY, Haptics.SCALE_DUTY, Haptics.SCALE_LENGTH);
        if (!shows(mode)) { mode = Patterns.MODE_BREATHE; }
    }

    // Whether UP and DOWN offer this mode, and whether a session's second DOWN may step to it.
    function shows(m as Number) as Boolean {
        return modesShown == 0 || m == Patterns.MODE_BREATHE || m == Patterns.MODE_SIT;
    }

    // The mode on offer after (dir 1) or before (dir -1) m, wrapping around.
    function stepMode(m as Number, dir as Number) as Number {
        var n = Patterns.stepMode(m, dir);
        for (var i = 0; i < Patterns.MODE_COUNT && !shows(n); i++) {
            n = Patterns.stepMode(n, dir);
        }
        return n;
    }

    // The set length of a session started in this mode, in ms. Minute is always one minute; Sit
    // has no set length and stops at the hour cap.
    function lengthMs(m as Number) as Number {
        var min = lenBreathe;
        if (m == Patterns.MODE_BRIEF) { min = lenBrief; }
        else if (m == Patterns.MODE_DARK) { min = lenDark; }
        else if (m == Patterns.MODE_MINUTE) { min = 1; }
        else if (m == Patterns.MODE_NOTE) { min = lenNote; }
        else if (m == Patterns.MODE_SIT) { return Patterns.LEN_MAX_MS; }
        return min * Patterns.MINUTE_MS;
    }

    // Tap strength for a session in this mode: the setting moved by the mode's offset.
    function strengthFor(m as Number) as Number {
        var s = strength + Patterns.strengthOffset(m);
        if (s < Haptics.SOFT) { return Haptics.SOFT; }
        if (s > Haptics.STRONG) { return Haptics.STRONG; }
        return s;
    }

    // Capitals only, each a character the caption font has, at most CAPTION_MAX of them.
    private function clean(s as String) as String {
        var chars = s.toUpper().toCharArray();
        var out = "";
        for (var i = 0; i < chars.size() && out.length() < CAPTION_MAX; i++) {
            var c = chars[i].toString();
            if (CAPTION_CHARS.find(c) != null) { out += c; }
        }
        return out;
    }

    private function number(key as String, dflt as Number, lo as Number, hi as Number) as Number {
        var v = read(key);
        var n = (v instanceof Number) ? (v as Number) : dflt;
        return (n < lo || n > hi) ? dflt : n;
    }

    private function flag(key as String, dflt as Boolean) as Boolean {
        var v = read(key);
        return (v instanceof Boolean) ? (v as Boolean) : dflt;
    }

    private function text(key as String, dflt as String) as String {
        var v = read(key);
        return (v instanceof String) ? (v as String) : dflt;
    }

    private function read(key as String) as Application.Properties.ValueType or Null {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
        }
        return v;
    }
}
