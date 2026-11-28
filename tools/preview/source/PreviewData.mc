import Toybox.Application;
import Toybox.Lang;

// Fixed sample readings for the README previews, applied over Metrics every frame. Compiled only
// into preview builds (tools/preview/preview.jungle); the annotation keeps it out of every normal
// build even if this file is ever moved into source/.
(:preview)
module PreviewData {

    // previewDay (tools/preview/resources, overridden per scenario):
    //   0 = a good day late in the week, intensity goal already met (the ring is complete);
    //   1 = a low-recovery day, 20% behind pace on intensity, to show how each mode treats low
    //       readings (and the ring's "now" notch ahead of the progress).
    // The clock, the date and the week position stay live, so everything drawn agrees with the date.
    function apply(m as Metrics, quiet as Boolean) as Void {
        var day = Application.Properties.getValue("previewDay");
        var low = (day instanceof Number) && (day as Number) == 1;
        m.hr             = quiet ? null : (low ? 72 : 64);   // quiet mode never holds a heart rate
        m.bodyBattery    = low ? 24 : 82;
        m.trainingStatus = low ? "Overreaching" : "Productive";
        m.recoveryMin    = (low ? 41 : 18) * 60;
        m.vo2Run         = 52;
        m.pred5kSec      = 24 * 60 + 10;
        m.steps          = low ? 3120 : 8432;
        m.stepGoal       = 10000;
        m.calories       = low ? 1520 : 2345;
        var goal = 150;
        m.intensityGoal  = goal;
        m.intensityMin   = low ? (goal * m.weekFrac * 0.8).toNumber() : 165;   // low: behind the live week
        m.batteryPct     = low ? 64 : 78;
        m.phoneConnected = true;
        m.notifications  = 0;
    }
}
