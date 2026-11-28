import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// The app's two timers, and the only caller of Engine.pump.
//  - The cue timer is set for the exact time of the engine's next event (a tap, a card moving on,
//    the end) and at most 1 s ahead; it repeats at that interval only if a callback never arrives,
//    so a lost callback cannot stop the session. Nothing ever pushes it later, so a cue plays within
//    a few ms of its time instead of on the next frame. It runs while the view is covered and while
//    the display is off.
//  - The frame timer repeats only while the screen moves: 100 ms, or 1 s while the display is dim.
//    It stops when nothing moves, while the view is covered and while the display is off. Frames
//    also pump, without the early window, so a late cue timer can only make a cue earlier.
// The documented default is three timers per app with a 50 ms minimum; this uses two, created
// once (Host.timer) and re-armed, never replaced.
class Scheduler {
    const FRAME_MS = 100;
    const FRAME_DIM_MS = 1000;
    const MIN_DELAY_MS = 50;     // the documented default minimum
    const MAX_DELAY_MS = 1000;   // a pump at least once a second, whatever is next
    const EARLY_MS = 20;         // the cue timer's pump plays an event this close to its time

    private var _e as Engine;
    private var _cue as Timer.Timer;
    private var _frame as Timer.Timer;
    private var _period as Number = 0;       // frame timer period; 0 = stopped
    private var _visible as Boolean = false;
    private var _dim as Boolean = false;     // display LOW_POWER
    private var _off as Boolean = false;     // display OFF
    private var _stopped as Boolean = false;
    private var _armed as Boolean = false;   // the cue timer is set
    private var _armedFor as Number = 0;     // raw clock time it fires at

    function initialize(engine as Engine) {
        _e = engine;
        _cue = Host.timer();
        _frame = Host.timer();
    }

    // SessionView.onShow / onHide.
    function show() as Void {
        _visible = true;
        _e.show(Host.now());
        pump(0);
    }

    function hide() as Void {
        _visible = false;
        _e.hide(Host.now());
        frame();
    }

    // AppBase.onStop: nothing runs after this.
    function stop() as Void {
        _stopped = true;
        _armed = false;
        _cue.stop();
        _frame.stop();
        _period = 0;
    }

    // AppBase.onDisplayModeChanged.
    function display(dim as Boolean, off as Boolean) as Void {
        _dim = dim;
        _off = off;
        frame();
        if (!off) { WatchUi.requestUpdate(); }
    }

    // The display is dimmed (LOW_POWER): the view draws its sparse frame.
    function dim() as Boolean { return _dim; }

    // A button (SessionDelegate). False hands it to the system, which closes the app.
    function input(what as Number) as Boolean {
        var used = _e.press(what, Host.now());
        if (!used) {
            stop();
            return false;
        }
        pump(0);
        return true;
    }

    // UP went down (SessionDelegate.onKeyPressed): the start card waits for a possible hold.
    function upDown() as Void {
        _e.upDown(Host.now());
    }

    function onCue() as Void {
        _armed = false;
        pump(EARLY_MS);
    }

    function onFrame() as Void {
        pump(0);
    }

    private function pump(early as Number) as Void {
        if (_stopped) { return; }
        var raw = Host.now();
        var next = _e.pump(raw, early);
        if (_e.state() == Engine.ST_EXIT) {   // the close screen ran out
            stop();
            System.exit();
        }
        arm(raw, next);
        frame();
        if (_visible && !_off) { WatchUi.requestUpdate(); }
    }

    // Set the cue timer for next ms from raw. It is never pushed later: a timer already set to
    // fire sooner stays, and its own pump arms the next time, so a frame or a key never turns an
    // exactly armed cue into a late one. A timer more than the cap overdue is set again. Waits stay
    // within the documented 50 ms minimum and a 1 s cap, and the cap never leaves a remainder under
    // the minimum.
    private function arm(raw as Number, next as Number) as Void {
        if (next < 0) {
            _cue.stop();
            _armed = false;
            return;
        }
        var delay = next;
        if (delay < MIN_DELAY_MS) {
            delay = MIN_DELAY_MS;
        } else if (delay >= MAX_DELAY_MS + MIN_DELAY_MS) {
            delay = MAX_DELAY_MS;
        }
        if (_armed && _armedFor - (raw + delay) <= 0 && raw - _armedFor < MAX_DELAY_MS) { return; }
        _cue.stop();
        Host.start(_cue, method(:onCue), delay, true);    // repeats only if a callback never came
        _armed = true;
        _armedFor = raw + delay;
    }

    private function frame() as Void {
        var p = 0;
        if (_visible && !_off && !_stopped) {
            var m = _e.motion();
            if (m == Engine.MOTION_FULL) { p = _dim ? FRAME_DIM_MS : FRAME_MS; }
            if (m == Engine.MOTION_SLOW) { p = FRAME_DIM_MS; }
        }
        if (p == _period) { return; }
        _frame.stop();
        _period = p;
        if (p > 0) { Host.start(_frame, method(:onFrame), p, true); }
    }
}
