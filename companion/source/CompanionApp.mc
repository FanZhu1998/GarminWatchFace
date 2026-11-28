import FanDesign;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Lifecycle only: builds the pieces, forwards system events, and publishes the complication the
// face looks for. Engine holds the logic, Scheduler the timers, SessionView the drawing, and Host
// every contact with the watch.
class CompanionApp extends Application.AppBase {
    private var _engine as Engine?;
    private var _sched as Scheduler?;

    function initialize() {
        AppBase.initialize();
    }

    // Launched from the app list, recent apps or the face (state[:launchedFromComplication]):
    // every entry gets the same hello and start card.
    function onStart(state as Dictionary?) as Void {
        publish();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var prefs = new Prefs();
        var haptics = new Haptics(prefs.tapScale);
        var engine = new Engine(prefs, haptics, Resume.offer(Host.wallNow()));
        engine.setVibeOff(Host.vibrationOff());
        var sched = new Scheduler(engine);
        _engine = engine;
        _sched = sched;
        begin(engine);
        return [new SessionView(engine, sched), new SessionDelegate(sched, engine)];
    }

    // Normal builds start the engine when the view first shows (the hello). README preview builds
    // (preview/preview.jungle) first run it to the scene's moment.
    (:live) private function begin(e as Engine) as Void {
    }

    (:preview) private function begin(e as Engine) as Void {
        PreviewScene.prepare(e);
    }

    function onStop(state as Dictionary?) as Void {
        var s = _sched;
        if (s != null) { s.stop(); }
        var e = _engine;
        if (e != null) {
            e.suspend(Host.now());
            System.println(e.timing());
        }
        SessionView.touch(true);   // however the app ends, the watch gets its touchscreen back
    }

    // Settings changed in Garmin Connect: the next start card uses them. A running session keeps
    // its timing and taps; only the display settings (IN and OUT, the time-left arc, Sit's
    // caption) change at once.
    function onSettingsChanged() as Void {
        var e = _engine;
        if (e != null) { e.setPrefs(new Prefs(), Host.now()); }
        WatchUi.requestUpdate();
    }

    // The display dimmed, switched off or came back. Cues keep their timer either way.
    function onDisplayModeChanged() as Void {
        var s = _sched;
        if (s == null) { return; }
        if (!(System has :getDisplayMode)) { return; }
        var m = System.getDisplayMode();
        s.display(m == System.DISPLAY_MODE_LOW_POWER, m == System.DISPLAY_MODE_OFF);
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        var e = _engine;
        if (e != null && aSymbol == :vibrateOn && aValue instanceof Boolean) {
            e.setVibeOff(!(aValue as Boolean));
            WatchUi.requestUpdate();
        }
    }

    // FanFace finds this app by its complication's labels (FanDesign.Companion). The long label is
    // fixed by the resource; the short one is published again so the two always match.
    private function publish() as Void {
        if (!(Toybox has :Complications) || !(Complications has :updateComplication)) { return; }
        try {
            Complications.updateComplication(0, { :shortLabel => FanDesign.Companion.LABEL });
        } catch (e) {
        }
    }
}
