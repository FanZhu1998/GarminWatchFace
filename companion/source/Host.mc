import Toybox.Application;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;

// The app's only contact with the watch: its clocks, timers, vibration motor, vibration setting and
// storage. Preview builds (preview/preview.jungle) swap each for a frozen stand-in, so a README
// image is the same on every run and never depends on what the simulator kept; normal builds
// exclude the (:preview) versions.
module Host {

    // Milliseconds since boot. Rolls over about 25 days after boot and every ~50 days after that;
    // Engine only ever uses differences between two readings.
    (:live) function now() as Number {
        return System.getTimer();
    }

    // Seconds since 1970 UTC, for the age of the resume record (it outlives the app).
    (:live) function wallNow() as Number {
        return Time.now().value();
    }

    // Every timer is created and started here, so preview builds never run one.
    function timer() as Timer.Timer {
        return new Timer.Timer();
    }

    (:live) function start(t as Timer.Timer, cb as Method() as Void, ms as Number, repeat as Boolean) as Void {
        t.start(cb, ms, repeat);
    }

    // One call to the motor. False when there is none or the call fails.
    (:live) function vibrate(p as Array<Attention.VibeProfile>) as Boolean {
        if (p.size() == 0 || !(Attention has :vibrate)) { return false; }
        try {
            Attention.vibrate(p);
        } catch (e) {
            return false;
        }
        return true;
    }

    // The watch's own vibration setting is off. The app still calls the motor and lets the system
    // decide; the start card says so.
    (:live) function vibrationOff() as Boolean {
        return !System.getDeviceSettings().vibrateOn;
    }

    (:live) function load(key as String) as Application.Storage.ValueType {
        try {
            return Application.Storage.getValue(key);
        } catch (e) {
        }
        return null;
    }

    (:live) function store(key as String, value as Application.Storage.ValueType) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (e) {
        }
    }

    (:live) function remove(key as String) as Void {
        try {
            Application.Storage.deleteValue(key);
        } catch (e) {
        }
    }

    // Preview builds: the clock stands at the scene's moment, no timer starts, nothing vibrates,
    // vibration counts as on, and storage holds nothing.
    (:preview) function now() as Number {
        return PreviewScene.atMs();
    }

    (:preview) function wallNow() as Number {
        return 0;
    }

    (:preview) function start(t as Timer.Timer, cb as Method() as Void, ms as Number, repeat as Boolean) as Void {
    }

    (:preview) function vibrate(p as Array<Attention.VibeProfile>) as Boolean {
        return p.size() > 0;
    }

    (:preview) function vibrationOff() as Boolean {
        return false;
    }

    (:preview) function load(key as String) as Application.Storage.ValueType {
        return null;
    }

    (:preview) function store(key as String, value as Application.Storage.ValueType) as Void {
    }

    (:preview) function remove(key as String) as Void {
    }
}
