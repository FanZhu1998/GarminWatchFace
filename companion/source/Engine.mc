import Toybox.Lang;

// The session state machine and its timeline. Pure logic: it never reads a clock itself, draws, or
// owns a Timer. Callers pass the raw millisecond clock (Host.now()) into every call; Haptics plays
// the signals and Resume stores the interrupted-session record.
//
//   IDLE -> HELLO -> CARD -> SESSION -> CLOSE -> EXIT
//              \-> OFFER -/   (OFFER only when an interrupted session can be resumed)
//
// Time. _ms is an app clock that advances by the measured difference between successive raw
// readings, never by counting callbacks, so a late or skipped timer callback never adds up. Every
// cue time is computed from its segment's start by multiplication, never by adding intervals, so a
// session is as accurate in its fifteenth minute as in its first. System.getTimer() rolls over; the
// 32-bit subtraction below normally wraps with it. A reading that still goes backwards counts as no
// time passed, and Scheduler pumps at least once a second, so at most a second is lost, once in
// about 25 days.
//
// A session is one or more segments. DOWN starts a new segment at the next breath; nothing ever
// changes mid-breath. A breath session ends on a breath boundary: the first one at or after the set
// length, so the last exhale always finishes.
class Engine {
    enum { ST_IDLE, ST_HELLO, ST_OFFER, ST_CARD, ST_SESSION, ST_CLOSE, ST_EXIT }
    enum { IN_UP, IN_DOWN, IN_START, IN_BACK, IN_MENU }
    enum { MOTION_NONE, MOTION_SLOW, MOTION_FULL }      // how often the screen changes
    enum { EV_END, EV_SWITCH, EV_CUE }                   // session events, in priority order

    const HELLO_MS = 1000;           // the hello tap, then the next card
    const CARD_MS = 2000;            // the start card before the first breath
    const CARD_SWITCH_MS = 3000;     // the start card after UP or DOWN changed the mode
    const OFFER_MS = 5000;           // the resume card
    const CLOSE_MS = 5000;           // the close after Brief or Dark ended by itself: START adds a minute
    const CLOSE_QUICK_MS = 1500;     // every other close: the end taps finish, then the app exits
    const CLOSE_MOTION_MS = 2000;    // the close screen moves this long, then holds still
    const LEAD_MS = 1000;            // quiet before the first breath of a resumed or reopened session
    const STALE_MS = 300;            // a breath tap or tick later than this is skipped, not played late
    const SAVE_EVERY_MS = 60000;     // the resume record is refreshed this often during a session
    const PASSES = 12;               // events one pump handles at most; a backlog continues next pump
    const ACK_MS = 300;              // a press that changed the session shows this long
    const SLIDE_MS = 600;            // the time-left arc slides this long when START moves the end
    const HELD_MS = 3600000;         // a card frozen under a menu has no end in sight
    const HOLD_GRACE_MS = 2000;      // UP held down on the start card: time for the hold to open the menu

    private var _prefs as Prefs;
    private var _h as Haptics;
    private var _offer as Resume.Record?;     // a resumable record found at launch

    private var _state as Number = ST_IDLE;
    private var _raw as Number = 0;           // the last raw clock reading
    private var _ms as Number = 0;            // app clock: ms since launch
    private var _deadline as Number = 0;      // app ms when HELLO, OFFER, CARD or CLOSE moves on
    private var _held as Boolean = false;     // that deadline is frozen while the view is covered
    private var _cardAt as Number = 0;        // app ms the card on screen appeared (it fades in)
    private var _mode as Number = 0;          // the mode on the card, or the one playing
    private var _picked as Boolean = false;   // UP or DOWN chose the card's mode
    private var _vibeOff as Boolean = false;  // the device's vibration setting is off

    // session (session ms count from _t0)
    private var _t0 as Number = 0;            // app ms at session time 0
    private var _runAt as Number = 0;         // app ms the session started, resumed or reopened
    private var _origin as Number = 0;        // the mode the session started in
    private var _basePattern as Number = 0;
    private var _cue as Number = 0;
    private var _exhale as Boolean = false;
    private var _strength as Number = 0;
    private var _len as Number = 0;           // set length, session ms
    private var _endAt as Number = 0;         // when it actually ends (a breath boundary), session ms
    private var _endWas as Number = 0;        // the end before START last moved it, session ms
    private var _rungKind as Array<Number> = [] as Array<Number>;     // what DOWN steps through
    private var _rungPattern as Array<Number> = [] as Array<Number>;
    private var _rung as Number = 0;
    private var _target as Number = 0;        // the rung DOWN asked for
    private var _switchAt as Number = -1;     // session ms where _target begins; -1 when none
    private var _kind as Number = 0;          // the playing segment
    private var _pattern as Number = 0;
    private var _segStart as Number = 0;
    private var _cycle as Number = 1;
    private var _cues as Array<Number> = [] as Array<Number>;   // one breath: (offset, signal) pairs
    private var _done as Number = -1;         // session ms of the last cue handled
    private var _ev as Number = EV_END;       // set by event()
    private var _cueSig as Number = 0;        // set by nextCue()
    private var _savedAt as Number = 0;       // app ms of the last record write
    private var _ackAt as Number = -60000;    // app ms of the last press that changed the session
    private var _slideAt as Number = -60000;  // app ms START last moved the end
    private var _closeAt as Number = 0;       // app ms CLOSE began
    private var _reopen as Boolean = false;   // START in CLOSE adds a minute
    private var _owedEnd as Boolean = false;  // the end taps are still to play
    private var _endDue as Number = 0;        // app ms they may play

    // timing record, printed once per run (System.println reaches a device log only if one exists)
    private var _fired as Number = 0;
    private var _skipped as Number = 0;
    private var _lateMax as Number = 0;

    function initialize(prefs as Prefs, haptics as Haptics, offer as Resume.Record?) {
        _prefs = prefs;
        _h = haptics;
        _mode = prefs.mode;
        // A session in a mode no longer on offer is not offered back either.
        if (offer != null && !prefs.shows(Resume.num(offer, "origin"))) {
            Resume.clear();
            offer = null;
        }
        _offer = offer;
    }

    // ---- Calls from Scheduler and the app ----

    // The view became visible: the first time, the app says hello; later, a frozen card restarts.
    function show(raw as Number) as Void {
        if (_state == ST_IDLE) {
            _raw = raw;
            _ms = 0;
            _state = ST_HELLO;
            _deadline = HELLO_MS;
            _cardAt = 0;
            _h.setStrength(_prefs.strengthFor(_mode));
            _h.play(Patterns.SIG_HELLO, _ms);
            return;
        }
        advance(raw);
        if (_held) {
            _held = false;
            var dwell = CARD_MS;
            if (_state == ST_HELLO) { dwell = HELLO_MS; }
            if (_state == ST_OFFER) { dwell = OFFER_MS; }
            _deadline = _ms + dwell;
            _cardAt = _ms;
        }
    }

    // The view was covered or the app is closing. A card never starts a session out of sight; a
    // running session keeps going (its cue timer keeps running) and its record is written now.
    function hide(raw as Number) as Void {
        if (_state == ST_HELLO || _state == ST_OFFER || _state == ST_CARD) { _held = true; }
        suspend(raw);
    }

    // onStop: write the record of a running session.
    function suspend(raw as Number) as Void {
        advance(raw);
        if (_state == ST_SESSION) { save(); }
    }

    // Handle whatever is due. early: how far ahead an event counts as due (Scheduler.EARLY_MS from
    // the cue timer, which was armed for it; 0 from frames and keys, which never play a cue early).
    // Returns the ms until the next timed event, or -1 when none.
    function pump(raw as Number, early as Number) as Number {
        advance(raw);
        for (var i = 0; i < PASSES; i++) {
            if (!handleOne(early)) { break; }
        }
        if (_state == ST_SESSION && _ms - _savedAt >= SAVE_EVERY_MS) { save(); }
        return nextIn();
    }

    // A button. True when used; false hands it to the system (BACK on a card or the close screen,
    // which closes the app).
    function press(input as Number, raw as Number) as Boolean {
        advance(raw);
        var st = _state;
        if (st == ST_HELLO) { st = (_offer != null) ? ST_OFFER : ST_CARD; }   // the hello takes the next card's keys
        if (st == ST_SESSION) { return pressSession(input); }
        if (st == ST_CARD || st == ST_OFFER) { return pressCard(input, st == ST_OFFER); }
        if (st == ST_CLOSE) { return pressClose(input); }
        return false;
    }

    // New settings: the card's mode follows unless UP or DOWN already picked one that is still on
    // offer, and an offer whose mode is no longer on offer is withdrawn. A running session keeps the
    // timing it started with; the view reads only the display settings (showWords, showLeft,
    // caption) live.
    function setPrefs(prefs as Prefs, raw as Number) as Void {
        advance(raw);
        _prefs = prefs;
        if (_offer != null && !prefs.shows(offerMode())) {
            decline();
            if (_state == ST_OFFER) { toCard(CARD_MS); }
        }
        if ((_state == ST_HELLO || _state == ST_OFFER || _state == ST_CARD) && (!_picked || !prefs.shows(_mode))) {
            _mode = prefs.mode;
        }
    }

    function setVibeOff(off as Boolean) as Void { _vibeOff = off; }

    // The settings menu may open over the start card only (the hello counts when no resume card
    // follows it).
    function menuAllowed() as Boolean {
        return _state == ST_CARD || (_state == ST_HELLO && _offer == null);
    }

    // UP went down on the start card. The system reports a hold of UP (the menu key) only once the
    // hold completes, so the card keeps at least HOLD_GRACE_MS ahead, time for a hold to reach the
    // menu, rather than starting the session under the finger. A short press then restarts the card
    // anyway.
    function upDown(raw as Number) as Void {
        advance(raw);
        if (_state != ST_CARD || _held) { return; }
        var left = _deadline - _ms;
        if (left >= HOLD_GRACE_MS) { return; }
        // A card already fading out climbs back from the step it shows instead of snapping to full.
        if (left < _ms - _cardAt) { _cardAt = _ms - ((left > 0) ? left : 0); }
        _deadline = _ms + HOLD_GRACE_MS;
    }

    // ---- Queries for drawing (raw: the clock reading for this frame) ----

    function state() as Number { return _state; }
    function mode() as Number { return _mode; }
    function kind() as Number { return _kind; }
    function pattern() as Number { return _pattern; }
    function prefs() as Prefs { return _prefs; }
    function vibeOff() as Boolean { return _vibeOff || !_h.available(); }
    function offering() as Boolean { return _offer != null; }

    // The mode the resume card offers.
    function offerMode() as Number {
        var r = _offer;
        return (r != null) ? Resume.num(r, "origin") : _mode;
    }

    // Dark keeps the screen black, also after DOWN switched it to Note.
    function isDark() as Boolean {
        return _origin == Patterns.MODE_DARK && (_state == ST_SESSION || _state == ST_CLOSE);
    }

    // The close after Brief or Dark ended by itself, while START can still add a minute.
    function canReopen() as Boolean {
        return _state == ST_CLOSE && _reopen;
    }

    function motion() as Number {
        if (_state == ST_HELLO || _state == ST_OFFER || _state == ST_CARD) { return MOTION_FULL; }
        if (isDark()) { return MOTION_NONE; }
        if (_state == ST_SESSION) {
            if (_kind == Patterns.KIND_BREATH || _kind == Patterns.KIND_STEP) { return MOTION_FULL; }
            if (_ms - _ackAt < ACK_MS || _ms - _slideAt < SLIDE_MS) { return MOTION_FULL; }
            if (_kind == Patterns.KIND_SILENT) { return MOTION_SLOW; }
            return MOTION_NONE;      // the tick: the screen changes only as each tick is handled
        }
        if (_state == ST_CLOSE && _ms - _closeAt < CLOSE_MOTION_MS) { return MOTION_FULL; }
        return MOTION_NONE;
    }

    // ms into the current breath, 0 .. cycle - 1; negative during the quiet lead before a resumed
    // or reopened breath. Meaningful in a breath segment only. It stops at the close.
    function cycleAt(raw as Number) as Number {
        var rel = sessionAt(raw) - _segStart;
        return (rel < 0) ? rel : rel % _cycle;
    }

    // Session ms, and ms since the playing segment began; both stop at the close.
    function sessionMsAt(raw as Number) as Number { return sessionAt(raw); }
    function segAgeAt(raw as Number) as Number { return sessionAt(raw) - _segStart; }

    // ms since the session started, resumed or reopened: the screen fades in from it.
    function runAgeAt(raw as Number) as Number { return msAt(raw) - _runAt; }

    // ms until a pending DOWN switches the session to Note, so the ring can fade out first; -1 when
    // no such switch is pending.
    function toNoteInAt(raw as Number) as Number {
        if (_state != ST_SESSION || _switchAt < 0 || _rungKind[_target] != Patterns.KIND_STEP) { return -1; }
        var d = _switchAt - (msAt(raw) - _t0);
        return (d > 0) ? d : 0;
    }

    // The card on screen (HELLO, OFFER or CARD): ms since it appeared, and until it gives way.
    function cardAgeAt(raw as Number) as Number { return msAt(raw) - _cardAt; }

    function cardLeftAt(raw as Number) as Number {
        if (_held) { return HELD_MS; }
        var end = _deadline;
        if (_state == ST_HELLO) { end += (_offer != null) ? OFFER_MS : CARD_MS; }
        return end - msAt(raw);
    }

    // A press changed the session less than ACK_MS ago: the view acknowledges it.
    function ackAt(raw as Number) as Boolean {
        return _state == ST_SESSION && msAt(raw) - _ackAt < ACK_MS;
    }

    // Note's word: 0, 1, 2 in turn; -1 outside a Note segment.
    function stepAt(raw as Number) as Number {
        if ((_state != ST_SESSION && _state != ST_CLOSE) || _kind != Patterns.KIND_STEP) { return -1; }
        var rel = sessionAt(raw) - _segStart;
        return (rel < 0) ? 0 : (rel / Patterns.STEP_MS) % 3;
    }

    // Time left as a fraction of the whole, 1 .. 0; -1 for Sit, which has no set length. When START
    // has just moved the end, it slides from the old fraction to the new one.
    function leftAt(raw as Number) as Float {
        if (_origin == Patterns.MODE_SIT || (_state != ST_SESSION && _state != ST_CLOSE)) { return -1.0; }
        var s = sessionAt(raw);
        var left = share(s, _endAt);
        var t = msAt(raw) - _slideAt;
        if (t < SLIDE_MS) {
            var was = share(s, _endWas);
            left = was + (left - was) * Patterns.ease(t.toFloat() / SLIDE_MS);
        }
        return left;
    }

    function closeAgeAt(raw as Number) as Number {
        return (_state == ST_CLOSE) ? msAt(raw) - _closeAt : 0;
    }

    function timing() as String {
        return "cues " + _fired + ", skipped " + _skipped + ", latest " + _lateMax + " ms";
    }

    // ---- Internals ----

    private function advance(raw as Number) as Void {
        var d = raw - _raw;
        _raw = raw;
        if (d > 0) { _ms += d; }
    }

    // App ms at a frame's clock reading, without moving the clock.
    private function msAt(raw as Number) as Number {
        var d = raw - _raw;
        return (d > 0) ? _ms + d : _ms;
    }

    // Session ms for drawing; it stops at the close.
    private function sessionAt(raw as Number) as Number {
        var m = (_state == ST_CLOSE) ? _closeAt : msAt(raw);
        return m - _t0;
    }

    // The part of [0, end) still ahead of session ms s, 1 .. 0.
    private function share(s as Number, end as Number) as Float {
        if (s <= 0 || end <= 0) { return 1.0; }
        if (s >= end) { return 0.0; }
        return (end - s).toFloat() / end;
    }

    private function handleOne(early as Number) as Boolean {
        if (_state == ST_SESSION) {
            var s = _ms - _t0;
            var when = event();
            if (s + early < when) { return false; }
            if (_ev == EV_END) {
                close(true);
            } else if (_ev == EV_SWITCH) {
                applySwitch();
            } else {
                var late = s - when;
                var stale = staleFor(_cueSig);
                if (stale >= 0 && late > stale) {
                    // Too late to mean anything (the app was held up): skip it and every older cue
                    // in one step, so a long stall never turns into a burst of taps.
                    _skipped += 1;
                    _done = s - stale - 1;
                } else if (_ms < _h.freeAt()) {
                    return false;   // the last vibration is still running: play this right after it
                } else {
                    _done = when;
                    if (_h.play(_cueSig, _ms)) {
                        _fired += 1;
                        if (late > _lateMax) { _lateMax = late; }
                    } else {
                        _skipped += 1;
                    }
                }
            }
            return true;
        }
        if (_state == ST_HELLO || _state == ST_OFFER || _state == ST_CARD || _state == ST_CLOSE) {
            if (_owedEnd && _ms >= _endDue) {
                if (_h.play(Patterns.SIG_END, _ms)) {
                    _owedEnd = false;
                } else if (_ms < _h.freeAt()) {
                    _endDue = _h.freeAt();       // the last tap is still running: right after it
                } else {
                    _owedEnd = false;            // no motor: the screen alone shows the close
                }
                return true;
            }
            if (!_held && _ms + early >= _deadline) {
                deadline();
                return true;
            }
        }
        return false;
    }

    // The next session event: the end, a DOWN switch, or a cue, whichever comes first. A cue at the
    // same moment as the end or a switch belongs to the old segment and never plays.
    private function event() as Number {
        var when = _endAt;
        _ev = EV_END;
        if (_switchAt >= 0 && _switchAt < when) {
            when = _switchAt;
            _ev = EV_SWITCH;
        }
        var at = nextCue();
        if (at >= 0 && at < when) {
            when = at;
            _ev = EV_CUE;
        }
        return when;
    }

    // Session ms of the first cue after the last one handled (and its signal in _cueSig); -1 when
    // the segment has no more cues.
    private function nextCue() as Number {
        var x = _done + 1;
        if (x < _segStart) { x = _segStart; }
        var rel = x - _segStart;
        if (_kind == Patterns.KIND_BREATH) {
            var c = rel / _cycle;
            var off = rel - c * _cycle;
            for (var i = 0; i < _cues.size(); i += 2) {
                if (_cues[i] >= off) {
                    _cueSig = _cues[i + 1];
                    return _segStart + c * _cycle + _cues[i];
                }
            }
            _cueSig = _cues[1];
            return _segStart + (c + 1) * _cycle + _cues[0];
        }
        if (_kind == Patterns.KIND_TICK) {
            _cueSig = Patterns.SIG_TICK;
            return _segStart + Patterns.tickAt(Patterns.tickIndex(rel));
        }
        if (_kind == Patterns.KIND_STEP) {
            _cueSig = Patterns.SIG_STEP;
            return _segStart + (rel + Patterns.STEP_MS - 1) / Patterns.STEP_MS * Patterns.STEP_MS;
        }
        if (x <= Patterns.MARK_MS) {                  // Sit: the one mark, counted from the start
            _cueSig = Patterns.SIG_MARK;
            return Patterns.MARK_MS;
        }
        return -1;
    }

    private function nextIn() as Number {
        if (_state == ST_SESSION) {
            var d = event() - (_ms - _t0);
            if (_ev == EV_CUE) {
                var f = _h.freeAt() - _ms;
                if (f > d) { d = f; }
            }
            return (d > 0) ? d : 0;
        }
        if (_state == ST_HELLO || _state == ST_OFFER || _state == ST_CARD || _state == ST_CLOSE) {
            var at = -1;
            if (!_held) { at = _deadline; }
            if (_owedEnd && (at < 0 || _endDue < at)) { at = _endDue; }
            if (at < 0) { return -1; }
            var d = at - _ms;
            return (d > 0) ? d : 0;
        }
        return -1;
    }

    private function deadline() as Void {
        if (_state == ST_HELLO) {
            if (_offer != null) {
                _state = ST_OFFER;
                _deadline = _ms + OFFER_MS;
            } else {
                _state = ST_CARD;            // the same start card stays on screen
                _deadline = _ms + CARD_MS;
            }
        } else if (_state == ST_OFFER) {
            // No answer: the offer lapses and the start card comes up in the interrupted mode, so
            // waiting without looking brings back the same mode, started afresh.
            var m = offerMode();
            decline();
            if (_prefs.shows(m)) {
                _mode = m;
                _picked = true;
            }
            toCard(CARD_MS);
        } else if (_state == ST_CARD) {
            start(_mode);
        } else if (_state == ST_CLOSE) {
            _state = ST_EXIT;
        }
    }

    // A new start card, which fades in.
    private function toCard(dwell as Number) as Void {
        _state = ST_CARD;
        _deadline = _ms + dwell;
        _cardAt = _ms;
    }

    private function decline() as Void {
        if (_offer != null) {
            _offer = null;
            Resume.clear();
        }
    }

    private function pressCard(input as Number, offer as Boolean) as Boolean {
        if (input == IN_BACK) {
            decline();
            _state = ST_EXIT;
            return false;
        }
        if (input == IN_START) {
            if (offer) { resume(); } else { start(_mode); }
            return true;
        }
        if (input == IN_UP || input == IN_DOWN) {
            if (offer) { _mode = offerMode(); }     // step from the mode the resume card shows
            decline();
            _mode = _prefs.stepMode(_mode, (input == IN_DOWN) ? 1 : -1);
            _picked = true;
            toCard(CARD_SWITCH_MS);
        }
        return true;   // IN_MENU: the delegate opens the settings menu when menuAllowed()
    }

    private function pressSession(input as Number) as Boolean {
        if (input == IN_BACK) {
            close(false);
        } else if (input == IN_DOWN) {
            if (lighter()) { _ackAt = _ms; }
        } else if (input == IN_START) {
            if (extend()) { _ackAt = _ms; }
        }
        return true;   // UP and MENU do nothing during a session
    }

    private function pressClose(input as Number) as Boolean {
        if (input == IN_BACK) {
            _state = ST_EXIT;
            return false;
        }
        if (input == IN_START && _reopen) { reopen(); }
        return true;
    }

    private function start(origin as Number) as Void {
        decline();
        _origin = origin;
        _len = _prefs.lengthMs(origin);
        _exhale = _prefs.exhaleTaps && origin != Patterns.MODE_DARK;
        _basePattern = (origin == Patterns.MODE_MINUTE) ? Patterns.P_4_6 : _prefs.pattern;
        _cue = _prefs.cue;
        _strength = _prefs.strengthFor(origin);
        _h.setStrength(_strength);
        ladder();
        _target = 0;
        _switchAt = -1;
        _t0 = freeNow();
        begin(0, 0);
        _owedEnd = false;
        _state = ST_SESSION;
        _runAt = _ms;
        save();
    }

    private function resume() as Void {
        var r = _offer as Resume.Record;
        _offer = null;
        _origin = Resume.num(r, "origin");
        _len = Resume.num(r, "length");
        _exhale = r["exhale"] as Boolean;
        _basePattern = Resume.num(r, "pattern");
        _cue = Resume.num(r, "cue");
        _strength = Resume.num(r, "strength");
        _h.setStrength(_strength);
        ladder();
        var rung = Resume.num(r, "rung");
        var point = Resume.num(r, "point");
        var seg = Resume.num(r, "seg");
        // A rung no longer on the ladder (Note hidden since): the last one, from the resume point.
        if (rung >= _rungKind.size()) { rung = _rungKind.size() - 1; seg = point; }
        _t0 = freeNow() + LEAD_MS - point;    // session time `point` comes LEAD_MS from now
        _target = rung;
        _switchAt = -1;
        begin(rung, seg);
        _done = point - 1;
        _owedEnd = false;
        _state = ST_SESSION;
        _runAt = _ms;
        save();
    }

    // What DOWN steps through: the session's own breath (or the tick), the lighter pattern, Note
    // (when Note is on offer).
    private function ladder() as Void {
        _rungKind = [] as Array<Number>;
        _rungPattern = [] as Array<Number>;
        if (_origin == Patterns.MODE_NOTE || _origin == Patterns.MODE_SIT) {
            _rungKind.add((_origin == Patterns.MODE_NOTE) ? Patterns.KIND_STEP : Patterns.KIND_SILENT);
            _rungPattern.add(0);
            return;
        }
        if (_cue == Patterns.CUE_TICK && Patterns.takesCue(_origin)) {
            _rungKind.add(Patterns.KIND_TICK);
            _rungPattern.add(_basePattern);
        } else {
            _rungKind.add(Patterns.KIND_BREATH);
            _rungPattern.add(_basePattern);
            if (_basePattern != Patterns.P_LIGHT) {
                _rungKind.add(Patterns.KIND_BREATH);
                _rungPattern.add(Patterns.P_LIGHT);
            }
        }
        if (_prefs.shows(Patterns.MODE_NOTE)) {
            _rungKind.add(Patterns.KIND_STEP);
            _rungPattern.add(0);
        }
    }

    // Start rung's segment at session ms `at`.
    private function begin(rung as Number, at as Number) as Void {
        _rung = rung;
        _kind = _rungKind[rung];
        _pattern = _rungPattern[rung];
        _segStart = at;
        _done = at - 1;
        if (_kind == Patterns.KIND_BREATH) {
            _cycle = Patterns.cycleMs(_pattern);
            _cues = Patterns.breathCues(_pattern, _exhale);
        }
        _mode = (_kind == Patterns.KIND_STEP) ? Patterns.MODE_NOTE : _origin;
        alignEnd();
    }

    // The end: a breath session ends on the first breath boundary at or after the set length, a
    // tick session on the first tick at or after it, Note and Sit at the set length.
    private function alignEnd() as Void {
        var rel = _len - _segStart;
        if (_kind == Patterns.KIND_BREATH) {
            var n = (rel + _cycle - 1) / _cycle;
            if (n < 1) { n = 1; }
            _endAt = _segStart + n * _cycle;
        } else if (_kind == Patterns.KIND_TICK) {
            _endAt = _segStart + Patterns.tickAt(Patterns.tickIndex(rel));
        } else {
            _endAt = _len;
        }
    }

    // DOWN: one rung lighter, from the next breath (or tick). A second DOWN before then goes on
    // to the rung after. False when there is no lighter rung.
    private function lighter() as Boolean {
        if (_target >= _rungKind.size() - 1) { return false; }
        _target += 1;
        if (_switchAt < 0) {
            var s = _ms - _t0;
            if (_done > s) { s = _done; }     // that breath's first tap has already played (early)
            _switchAt = nextBoundary(s);
        }
        return true;
    }

    private function nextBoundary(s as Number) as Number {
        if (s < _segStart) { return _segStart; }
        var rel = s - _segStart;
        if (_kind == Patterns.KIND_BREATH) { return _segStart + (rel / _cycle + 1) * _cycle; }
        if (_kind == Patterns.KIND_TICK) { return _segStart + Patterns.tickAt(Patterns.tickIndex(rel + 1)); }
        return s;   // not reached: Note and Sit are the last rung
    }

    private function applySwitch() as Void {
        var at = _switchAt;
        _switchAt = -1;
        begin(_target, at);
        save();
    }

    // START in Brief and Dark: one more minute, up to the hour cap. False at the cap.
    private function extend() as Boolean {
        if (!Patterns.extendable(_origin) || _len + Patterns.EXTEND_MS > Patterns.LEN_MAX_MS) { return false; }
        _endWas = _endAt;
        _len += Patterns.EXTEND_MS;
        alignEnd();
        _slideAt = _ms;
        save();
        return true;
    }

    // BACK (natural false) or the end (true): the end taps, then the close screen.
    private function close(natural as Boolean) as Void {
        _state = ST_CLOSE;
        _closeAt = _ms;
        _reopen = natural && Patterns.extendable(_origin);
        _deadline = _ms + (_reopen ? CLOSE_MS : CLOSE_QUICK_MS);
        _switchAt = -1;
        _owedEnd = true;
        _endDue = _ms;
        Resume.clear();
    }

    // START on the close screen after Brief or Dark ended by itself: one more minute, from a fresh
    // breath after a short lead.
    private function reopen() as Void {
        var at = freeNow() + LEAD_MS - _t0;
        if (at + Patterns.EXTEND_MS > Patterns.LEN_MAX_MS) { return; }
        _endWas = _endAt;
        _len = at + Patterns.EXTEND_MS;
        _reopen = false;
        _owedEnd = false;
        _target = _rung;
        _switchAt = -1;
        begin(_rung, at);
        _state = ST_SESSION;
        _runAt = _ms;
        _slideAt = _ms;
        save();
    }

    // How late a cue may still play, in ms; -1 when it always plays. Breath taps and ticks are
    // only worth their exact moment; a Note step still marks the word in its first half; Sit's
    // ten-minute tap happens once and is never dropped.
    private function staleFor(sig as Number) as Number {
        if (sig == Patterns.SIG_MARK) { return -1; }
        if (sig == Patterns.SIG_STEP) { return Patterns.STEP_MS / 2; }
        return STALE_MS;
    }

    // Now, or when the last vibration has finished if that is later.
    private function freeNow() as Number {
        var f = _h.freeAt();
        return (f > _ms) ? f : _ms;
    }

    // Where a resumed session picks up: the start of the breath (or Note word) in progress.
    private function resumePoint(s as Number) as Number {
        if (s <= _segStart) { return _segStart; }
        var rel = s - _segStart;
        if (_kind == Patterns.KIND_BREATH) { return _segStart + rel / _cycle * _cycle; }
        if (_kind == Patterns.KIND_STEP) { return _segStart + rel / Patterns.STEP_MS * Patterns.STEP_MS; }
        return s;
    }

    private function save() as Void {
        if (_state != ST_SESSION) { return; }
        var point = resumePoint(_ms - _t0);
        var pending = (_switchAt >= 0);       // a pending DOWN takes effect at the resume point
        Resume.save({
            "v" => Resume.RECORD_VERSION,
            "at" => Host.wallNow(),
            "origin" => _origin,
            "pattern" => _basePattern,
            "cue" => _cue,
            "exhale" => _exhale,
            "strength" => _strength,
            "length" => _len,
            "rung" => pending ? _target : _rung,
            "seg" => pending ? point : _segStart,
            "point" => point
        } as Resume.Record);
        _savedAt = _ms;
    }
}
