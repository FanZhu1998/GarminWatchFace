import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// The settings a sideloaded build can change on the watch (phone settings reach store and beta
// installs only), opened by holding UP on the start card. A list setting steps to its next value
// when selected; a switch toggles. Each change is written to the app's properties and applies from
// the next start card, like a change made in Garmin Connect. Lengths, the modes shown and Sit's
// caption stay phone settings. Seven items, the most a watch list should hold.
module SettingsMenu {

    function build(p as Prefs) as WatchUi.Menu2 {
        var m = new WatchUi.Menu2({ :title => Rez.Strings.MenuTitle });
        m.addItem(list(p, "mode", Rez.Strings.SetMode));
        m.addItem(list(p, "pattern", Rez.Strings.SetPattern));
        m.addItem(list(p, "cue", Rez.Strings.SetCue));
        m.addItem(list(p, "strength", Rez.Strings.SetStrength));
        m.addItem(new WatchUi.ToggleMenuItem(Rez.Strings.SetExhaleTaps, null, "exhaleTaps", p.exhaleTaps, null));
        m.addItem(new WatchUi.ToggleMenuItem(Rez.Strings.SetShowWords, null, "showWords", p.showWords, null));
        m.addItem(new WatchUi.ToggleMenuItem(Rez.Strings.SetShowLeft, null, "showLeft", p.showLeft, null));
        return m;
    }

    // The names of a list setting's values, in value order.
    function values(key as String) as Array<ResourceId> {
        if (key.equals("mode")) {
            return [Rez.Strings.ModeBreathe, Rez.Strings.ModeBrief, Rez.Strings.ModeDark,
                    Rez.Strings.ModeMinute, Rez.Strings.ModeNote, Rez.Strings.ModeSit] as Array<ResourceId>;
        }
        if (key.equals("pattern")) {
            return [Rez.Strings.Pattern46, Rez.Strings.Pattern47, Rez.Strings.Pattern48,
                    Rez.Strings.Pattern345, Rez.Strings.PatternDouble] as Array<ResourceId>;
        }
        if (key.equals("cue")) {
            return [Rez.Strings.CueBreath, Rez.Strings.CueTick] as Array<ResourceId>;
        }
        return [Rez.Strings.StrengthSoft, Rez.Strings.StrengthNormal, Rez.Strings.StrengthStrong] as Array<ResourceId>;
    }

    // A list setting's value in p.
    function value(p as Prefs, key as String) as Number {
        if (key.equals("mode")) { return p.mode; }
        if (key.equals("pattern")) { return p.pattern; }
        if (key.equals("cue")) { return p.cue; }
        return p.strength;
    }

    // The value after v: the next mode on offer, or the next entry, wrapping around.
    function next(p as Prefs, key as String, v as Number) as Number {
        if (key.equals("mode")) { return p.stepMode(v, 1); }
        return (v + 1) % values(key).size();
    }

    // Writes one property; a stale build without the key changes nothing.
    function write(key as String, v as Number or Boolean) as Void {
        try {
            Application.Properties.setValue(key, v);
        } catch (e) {
        }
    }

    function list(p as Prefs, key as String, label as ResourceId) as WatchUi.MenuItem {
        return new WatchUi.MenuItem(label, values(key)[value(p, key)], key, null);
    }
}

class SettingsMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _e as Engine;

    function initialize(engine as Engine) {
        Menu2InputDelegate.initialize();
        _e = engine;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var key = item.getId() as String;
        if (item instanceof WatchUi.ToggleMenuItem) {
            SettingsMenu.write(key, (item as WatchUi.ToggleMenuItem).isEnabled());
        } else {
            var p = new Prefs();
            var v = SettingsMenu.next(p, key, SettingsMenu.value(p, key));
            SettingsMenu.write(key, v);
            item.setSubLabel(SettingsMenu.values(key)[v]);
        }
        _e.setPrefs(new Prefs(), Host.now());
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
