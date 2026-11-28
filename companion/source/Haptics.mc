import Toybox.Attention;
import Toybox.Lang;

// Every vibration the app plays: one short profile per signal, scaled by the tap strength, and
// never two calls at once.
//
// Attention.vibrate plays 1 to 8 VibeProfile segments in sequence. How long one call may run and
// whether a second call queues or cuts in are not documented, so every cue is its own call of at
// most three segments (0.65 s at the longest), a zero-duty segment is the only pause inside a
// call, and play() refuses a call while the previous one may still be running.
class Haptics {
    // Tap strength presets (the "strength" setting).
    enum { SOFT, NORMAL, STRONG }
    // How a preset changes a profile (the hidden "tapScale" property): the duty cycle, times 0.7, 1.0
    // or 1.3 and at most 100, or for a motor that ignores duty the length of every vibrating segment
    // (2/3, 1, 3/2: a 120 ms tap becomes 80 / 120 / 180 ms). Pauses keep their length either way.
    enum { SCALE_DUTY, SCALE_LENGTH }

    const GUARD_MS = 40;       // quiet after a profile before the next call may start
    const ON_MIN_MS = 40;      // shortest vibrating segment ever requested

    const DUTY_PCT = [70, 100, 130] as Array<Number>;
    const LEN_NUM = [2, 1, 3] as Array<Number>;
    const LEN_DEN = [3, 1, 2] as Array<Number>;

    // Profiles at Normal as (duty %, ms) pairs, indexed by Patterns.SIG_*. Short on purpose: a tap,
    // never a swell.
    const BASE = [
        [] as Array<Number>,            // SIG_NONE
        [30, 100],                      // SIG_HELLO   one soft tap
        [50, 120],                      // SIG_TAP     one tap per second of inhale
        [50, 60, 0, 80, 50, 60],        // SIG_TOPUP   two quick taps: the second inhale
        [45, 100, 0, 150, 30, 100],     // SIG_EXHALE  two soft falling taps (optional)
        [55, 60, 0, 120, 35, 60],       // SIG_TICK    tick-tock
        [40, 80],                       // SIG_STEP    Note: one light tap
        [30, 100],                      // SIG_MARK    Sit: one soft tap
        [40, 150, 0, 200, 40, 150]      // SIG_END     two soft taps
    ] as Array<Array<Number>>;

    private var _ok as Boolean;                 // the device has a vibration motor
    private var _scale as Number;
    private var _strength as Number = NORMAL;
    private var _freeAt as Number = 0;          // app ms (Engine's clock) when a call may start
    private var _set as Array<Array<Attention.VibeProfile>> = [] as Array<Array<Attention.VibeProfile>>;
    private var _len as Array<Number> = [] as Array<Number>;   // total ms per signal

    function initialize(scale as Number) {
        _ok = (Attention has :vibrate);
        _scale = scale;
        build();
    }

    function setStrength(s as Number) as Void {
        if (s < SOFT) { s = SOFT; }
        if (s > STRONG) { s = STRONG; }
        if (s != _strength) {
            _strength = s;
            build();
        }
    }

    function strength() as Number { return _strength; }
    function available() as Boolean { return _ok; }
    function freeAt() as Number { return _freeAt; }
    function lengthOf(sig as Number) as Number { return _len[sig]; }

    // Plays one signal at app time now. False when there is no motor, the call fails, or the
    // previous call may still be running; the caller decides whether to skip the cue or retry it.
    function play(sig as Number, now as Number) as Boolean {
        if (!_ok || sig <= Patterns.SIG_NONE || sig >= Patterns.SIG_COUNT || now < _freeAt) {
            return false;
        }
        if (!buzz(_set[sig])) { return false; }
        _freeAt = now + _len[sig] + GUARD_MS;
        return true;
    }

    private function build() as Void {
        _set = [] as Array<Array<Attention.VibeProfile>>;
        _len = [] as Array<Number>;
        for (var i = 0; i < BASE.size(); i++) {
            var base = BASE[i];
            var segs = [] as Array<Attention.VibeProfile>;
            var total = 0;
            for (var j = 0; j + 1 < base.size(); j += 2) {
                var duty = base[j];
                var ms = base[j + 1];
                if (duty > 0) {
                    if (_scale == SCALE_LENGTH) {
                        ms = ms * LEN_NUM[_strength] / LEN_DEN[_strength];
                        if (ms < ON_MIN_MS) { ms = ON_MIN_MS; }
                    } else {
                        duty = (duty * DUTY_PCT[_strength] + 50) / 100;
                        if (duty > 100) { duty = 100; }
                    }
                }
                if (_ok) { segs.add(new Attention.VibeProfile(duty, ms)); }
                total += ms;
            }
            _set.add(segs);
            _len.add(total);
        }
    }

    // The one call to the motor, through Host (preview builds never vibrate); protected so a unit
    // test can count calls instead.
    protected function buzz(p as Array<Attention.VibeProfile>) as Boolean {
        return Host.vibrate(p);
    }
}
