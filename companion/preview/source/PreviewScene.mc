import Toybox.Application;
import Toybox.Lang;

// Frozen scenes for the README images, compiled only into preview builds (preview/preview.jungle);
// the annotation keeps it out of every normal build even if this file is ever moved into source/.
// A scene is the real app, opened in its mode at launch (a scenario folder may override `mode` and
// other settings) and stopped at one moment, previewAtMs after launch. prepare() runs the engine
// there one event at a time, as perfect timers would; Host's preview stand-ins then hold the clock
// still, start no timer, never vibrate and keep nothing, so a capture is the same on every run.
(:preview)
module PreviewScene {
    var _at as Number = -1;

    // The scene's moment, ms since launch (read once).
    function atMs() as Number {
        if (_at < 0) {
            var v = null;
            try {
                v = Application.Properties.getValue("previewAtMs");
            } catch (e) {
            }
            _at = (v instanceof Number) ? (v as Number) : 0;
        }
        return _at;
    }

    // Runs the engine from launch to atMs(), from each event straight to the next.
    function prepare(e as Engine) as Void {
        var at = atMs();
        e.show(0);
        var t = 0;
        for (var i = 0; i < 5000; i++) {
            var next = e.pump(t, 0);
            if (t >= at || next < 0) { return; }
            t += (next > 0) ? next : 1;
            if (t > at) { t = at; }
        }
    }
}
