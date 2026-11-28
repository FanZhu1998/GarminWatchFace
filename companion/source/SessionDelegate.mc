import Toybox.Lang;
import Toybox.WatchUi;

// Buttons only. A plain InputDelegate, so no touch gesture is mapped to a behavior: on this watch a
// tap would otherwise arrive as START (onSelect), a swipe up as DOWN and an edge swipe as BACK.
// Every touch event is swallowed here; SessionView also switches touch off while it is shown.
// Keys act in onKey, which the system sends for a completed press; holding UP arrives as KEY_MENU,
// so UP going down only tells the start card to wait for a possible hold.
class SessionDelegate extends WatchUi.InputDelegate {
    private var _s as Scheduler;
    private var _e as Engine;

    function initialize(scheduler as Scheduler, engine as Engine) {
        InputDelegate.initialize();
        _s = scheduler;
        _e = engine;
    }

    function onKey(keyEvent as WatchUi.KeyEvent) as Boolean {
        var k = keyEvent.getKey();
        if (k == WatchUi.KEY_ENTER || k == WatchUi.KEY_START) { return _s.input(Engine.IN_START); }
        if (k == WatchUi.KEY_UP) { return _s.input(Engine.IN_UP); }
        if (k == WatchUi.KEY_DOWN) { return _s.input(Engine.IN_DOWN); }
        if (k == WatchUi.KEY_ESC) { return _s.input(Engine.IN_BACK); }
        if (k == WatchUi.KEY_MENU) {
            // Hold UP: the settings menu, over the start card only. The card is held before the
            // push, and again by SessionView.onHide, so a timer that fires in between cannot start
            // a session under the menu.
            if (_e.menuAllowed()) {
                _s.hide();
                WatchUi.pushView(SettingsMenu.build(_e.prefs()), new SettingsMenuDelegate(_e), WatchUi.SLIDE_LEFT);
                return true;
            }
            return _s.input(Engine.IN_MENU);
        }
        return false;
    }

    // Not consumed, so the press still arrives in onKey (as UP, or as MENU when held).
    function onKeyPressed(keyEvent as WatchUi.KeyEvent) as Boolean {
        if (keyEvent.getKey() == WatchUi.KEY_UP) { _s.upDown(); }
        return false;
    }

    function onTap(clickEvent as WatchUi.ClickEvent) as Boolean { return true; }
    function onHold(clickEvent as WatchUi.ClickEvent) as Boolean { return true; }
    function onRelease(clickEvent as WatchUi.ClickEvent) as Boolean { return true; }
    function onSwipe(swipeEvent as WatchUi.SwipeEvent) as Boolean { return true; }
    function onDrag(dragEvent as WatchUi.DragEvent) as Boolean { return true; }
    function onFlick(flickEvent as WatchUi.FlickEvent) as Boolean { return true; }
}
