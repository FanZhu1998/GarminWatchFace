import FanDesign;
import Toybox.Lang;
import Toybox.System;

// Formatting helpers and the semantic color rules (bull / bear only), with how loudly they speak.
module Fmt {
    // How a verdict about the body is shown, chosen by the view from the settings:
    //   VERDICTS_COLOR  the training view: bull green, bear red
    //   VERDICTS_SOFT   quiet mode, Soft style: bear recedes to MUTED, bull stays green
    //   VERDICTS_WORDS  quiet mode, Words style (the default): no verdict color at all, and a
    //                   negative status reads as the plan Garmin suggests for it, so a verdict is
    //                   read when you choose to, never seen at a glance
    enum { VERDICTS_COLOR, VERDICTS_SOFT, VERDICTS_WORDS }

    function hours(c as System.ClockTime) as String {
        var h = c.hour;
        if (System.getDeviceSettings().is24Hour) {
            return h.format("%02d");
        }
        h = h % 12;
        if (h == 0) { h = 12; }
        return h.toString();
    }

    function time(c as System.ClockTime) as String {
        return hours(c) + ":" + c.min.format("%02d");
    }

    function num(v as Number?) as String {
        return (v == null) ? "--" : v.toString();
    }

    // Rail cells fit four glyphs of the value font: 842, 6.4K, 12K.
    function thousands(v as Number?) as String {
        if (v == null) { return "--"; }
        if (v < 1000) { return v.toString(); }
        if (v < 10000) { return (v / 1000).toString() + "." + ((v % 1000) / 100).toString() + "K"; }
        return (v / 1000).toString() + "K";
    }

    // Calories burned: shown as the exact integer (e.g. 850, 2345). A day's burn stays within four
    // digits, which fits the rail cell in the tabular value font.
    function kcal(v as Number?) as String {
        return (v == null) ? "--" : v.toString();
    }

    function mmss(sec as Number?) as String {
        if (sec == null || sec <= 0) { return "--"; }
        return (sec / 60).toString() + ":" + (sec % 60).format("%02d");
    }

    // minutes -> whole hours, rounded up (REC 18H)
    function hoursUp(min as Number) as Number {
        return (min + 59) / 60;
    }

    // Body Battery: >= 80 go heavy (bull), < 30 recover (bear), else accent.
    function bbColor(bb as Number?, verdicts as Number) as Number {
        if (bb == null) { return Theme.ACCENT; }
        if (bb < 30)  { return bear(verdicts); }
        if (bb >= 80) { return bull(verdicts); }
        return Theme.ACCENT;
    }

    // Garmin's verdict on cumulative load, rendered as bull / bear.
    function statusColor(s as String, verdicts as Number) as Number {
        if (s.equals("PRODUCTIVE") || s.equals("PEAKING")) { return bull(verdicts); }
        if (s.equals("UNPRODUCTIVE") || s.equals("OVERREACHING") || s.equals("DETRAINING") || s.equals("STRAINED")) { return bear(verdicts); }
        return Theme.ACCENT;
    }

    // The status as shown: Garmin's word, or in Words style the plan from Garmin's own advice for a
    // negative status (Overreaching: add lighter training; Unproductive, Strained: attend to rest,
    // nutrition and stress; Detraining: increase the load).
    function statusWord(s as String, verdicts as Number) as String {
        if (verdicts != VERDICTS_WORDS) { return s; }
        if (s.equals("OVERREACHING")) { return "EASE OFF"; }
        if (s.equals("UNPRODUCTIVE") || s.equals("STRAINED")) { return "REST WELL"; }
        if (s.equals("DETRAINING")) { return "BUILD UP"; }
        return s;
    }

    // Recovery READY is good news: bull green where verdicts have color, MUTED like the hours in Words.
    function readyColor(verdicts as Number) as Number {
        return (verdicts == VERDICTS_WORDS) ? Theme.MUTED : Theme.BULL;
    }

    // A good verdict about the body: green, except in Words, which shows no verdict color.
    function bull(verdicts as Number) as Number {
        return (verdicts == VERDICTS_WORDS) ? Theme.ACCENT : Theme.BULL;
    }

    // A bear verdict about the body: red in the training view, MUTED in Soft quiet mode, and no
    // verdict color in Words. Low watch battery is not a body state, so the view keeps its red in
    // every mode.
    function bear(verdicts as Number) as Number {
        if (verdicts == VERDICTS_WORDS) { return Theme.ACCENT; }
        return (verdicts == VERDICTS_SOFT) ? Theme.MUTED : Theme.BEAR;
    }
}
