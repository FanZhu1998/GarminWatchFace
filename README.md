# FanFace

**A training-dashboard watch face for the Garmin epix Pro (Gen 2), designed like a page from
[fan-zhu.com](https://fan-zhu.com).** One steel-blue hue, two verdict colors, and a strict typographic
grid turn a wristful of training metrics into something that reads at a glance and looks like a
finished product, not a sports HUD. By default it runs in **quiet mode**, which keeps live heart rate
off the face and lets verdicts be read rather than seen.

<p align="center">
  <img src="docs/preview-v4.png" alt="FanFace on the epix Pro (Gen 2) 47 mm in quiet mode: date, time, training status, a stats panel with steps, Body Battery, and calories, and the weekly intensity ring completed in a light steel-blue" width="360">
  <br>
  <em>Quiet mode with the week's intensity goal met, so the outer ring is lit. Rendered by the Connect IQ
  simulator at the 47 mm display's native 416 × 416 px (sample data).</em>
</p>

The face answers three training questions in one glance:

1. **Can I go hard today?** Body Battery and recovery time.
2. **Is my load trending the right way?** Training Status, running VO2max, and 5K race prediction.
3. **Am I banking enough cardio this week?** Weekly intensity minutes versus goal, drawn as the outer ring.

The central panel keeps the three numbers you check most, steps (live heart rate in the training view),
Body Battery, and calories burned today, large and legible. Steps collapse to at most four glyphs
(`842`, `8.4K`, `12K`) and calories show as the exact integer (`850`, `2345`), so every value fits its
cell in the tabular value font.

## What's new

November 2026:

- **Kern, a companion watch app.** A haptic breathing pacer and focus timer in FanFace's design,
  opened from the watch's app list or from the face with a touch and hold. See
  [The companion watch app](#the-companion-watch-app).
- **FanDesign 2.0.0.** The labels that link the two apps live in `FanDesign.Companion`, a module named
  for its role, and a large-capitals font, `WordFont`, joins the font roles. See
  [Shared design system](#shared-design-system-the-fandesign-barrel).
- **Quiet mode, on by default.** Steps take the place of live heart rate, and verdicts come in two
  styles: *Words* (no verdict colors; a negative training status reads as its plan, such as EASE OFF)
  and *Soft* (low readings muted, good news green). See [Quiet mode](#quiet-mode).
- **The ring is now a weekly dial.** A bead marks the tip of the week's intensity minutes, a notch
  marks "now" in the week, and the whole ring lights up in a lighter steel once the goal is met. See
  [Color](#color).
- **Finer typography.** The time's colon and the middle dots sit centered on the figures, small caps
  are letterspaced by role, and seconds are off by default, so the time sits on the face's axis. See
  [Fonts](#fonts).
- **A shared design system.** Color tokens and fonts moved into the FanDesign Monkey Barrel. See
  [Shared design system](#shared-design-system-the-fandesign-barrel).
- **Previews from the real face.** Every image of the face in this README is regenerated from simulator
  renders by one script. See [README previews](#readme-previews).

## Quiet mode

Quiet mode is on by default. It makes the face calmer to glance at all day without changing its layout:

- **Steps in place of live heart rate.** Heart rate is the most restless number on the face, so quiet
  mode shows today's steps in that cell instead, and the face does not subscribe to the heart-rate feed
  at all.
- **Verdicts are read, not seen.** In the default *Words* style no reading changes the face's color:
  Body Battery and Training Status stay in the accent steel, and a negative status reads as the plan
  Garmin suggests for it, **EASE OFF** (Overreaching), **REST WELL** (Unproductive,
  Strained) or **BUILD UP** (Detraining). The *Soft* style keeps color, quieter: a low Body Battery
  (under 30) or a negative status in the muted label tone, good news in green. Either way the watch's own
  low-battery red stays, since it is about the watch.
- **Everything else is unchanged:** the Body Battery value itself, recovery time, calories, VO2max, and
  the 5K prediction.

Quiet mode, its style, and seconds are app settings (Garmin Connect or the Connect IQ Store app →
FanFace). Off, quiet mode gives the training view: live heart rate in the left cell, where touch and hold
opens the heart-rate glance, and verdicts in green and red. Phone settings reach store and beta installs
only; for a sideloaded build, set the defaults in `resources/settings/properties.xml` before building
(see [Sideload to the watch](#sideload-to-the-watch) for picking up a changed default). In the
simulator, use File → Edit Persistent Storage → Edit Application.Properties data.

<table align="center">
  <tr>
    <td align="center"><img src="docs/preview-v4-quiet-low.png" alt="Quiet mode on a low-recovery day: steps in the left cell; Body Battery 24 in the accent tone and the coach line reading EASE OFF · REC 41H" width="300"></td>
    <td align="center"><img src="docs/preview-v4-training-low.png" alt="Training view on the same day: live heart rate in the left cell; Body Battery 24 and Overreaching in red" width="300"></td>
  </tr>
  <tr>
    <td align="center"><em>Quiet mode (default, Words style)</em></td>
    <td align="center"><em>Training view (quiet mode off)</em></td>
  </tr>
</table>

<p align="center"><em>The same low-recovery day: the ring's "now" notch sits ahead of the bead, so the
week's intensity is behind pace.</em></p>

## Highlights

- **An industrial typographic system.** The whole face is set in DIN 1451 (via the OFL D-DIN revival),
  the German engineering/signage standard, shipped as hand-generated bitmap fonts sized for a 33 mm
  screen: an ~84 px time, ~31 px stat values, and labels no smaller than a readable ~17 px cap height.
  Digits are tabular, so changing numbers never jitter. Punctuation is case-sensitive: the time's colon
  and the middle dots sit centered on the figures, where DIN otherwise sets them low for lowercase. Small
  caps are letterspaced by role, widest on the date eyebrow, as on the site. Seconds are off by default,
  so the time sits centered on the face's axis.
- **One hue, two verdicts.** The palette is ported from the site's dark theme: a single steel-blue hue
  carries the chrome and the data, and green and red are reserved for verdicts (see [Color](#color)).
- **The ring is a weekly dial.** While the week fills, a bead marks the tip of your intensity minutes and
  a notch marks "now" in the week, so on pace, ahead or behind reads at a glance, with no extra number.
- **System-computed training metrics.** Body Battery, Training Status, recovery time, VO2max, and the
  5K prediction come from Garmin's Complications API, the same numbers the watch's own glances show, with
  `ActivityMonitor` and `UserProfile` as fallbacks. Every metric degrades gracefully to `--` when the
  watch has not computed it yet, and a missing sensor never crashes the face.
- **Built for battery.** Data is pulled at most once per minute, never per second. Fonts load once. There
  are no timers and no animation. The always-on view draws only the time, in a dimmed tone on black,
  micro-shifted each minute to protect the AMOLED panel, well inside Garmin's pixel budget.
- **One design, three watches.** Every coordinate is a fraction of the screen, so the 42 mm, 47 mm, and
  51 mm epix Pro all render the same proportioned face from one code base.
- **Touch and hold to drill in.** Holding the Body Battery or calories cell opens that metric's native
  Garmin glance, and holding the steps cell opens the [companion watch app](#the-companion-watch-app)
  when it is installed.
- **A shared design system.** Color tokens and fonts live in a Monkey Barrel
  ([FanDesign](#shared-design-system-the-fandesign-barrel)), shared by the face and its companion app.
- **Real-size and README preview tools.** Because the simulator draws the watch several times larger than
  life, `tools/preview/` mirrors the simulated display at its real physical size, so type is judged the
  way it will be worn. The same folder regenerates the face's images in this README from the real face.

## Layout

```
         SUN · SEP 13                 date            letterspaced eyebrow, tight above the time
            10:08                     time            DIN 1451 (D-DIN), centered colon; seconds optional
     PRODUCTIVE · REC 18H             coach line      training status (in Words style a negative one reads as its plan)
   ──────────┬────────┬──────────     panel top rule (also the coach underline), visible steel
     8.4K    │   82   │   2345        values          accent (Body Battery tints as a verdict, except in Words style)
     STEPS   │  BODY  │   CAL         labels          muted; the left cell is HR in the training view
   ──────────┴────────┴──────────     panel bottom rule
        VO2 52 · 5K 24:10             footer
          ● 78% · 3                   phone dot, battery, notifications
```

Vertical rhythm: the whole stack is centered in the circle (not sitting low), so the top does not read
as dead space. Three even zones: date+time, coach+panel, footer+battery. The date+time pair rides high
enough that the gap below the time (into the coach line) matches the gap below the panel (into the
footer), so no zone feels crowded. The middle zone is one framed stats panel whose top rule doubles as
the coach line's underline, so there is a single strong divider rather than two faint ones; each cell's
value and label are centered between the rules. Structural rules use a brighter steel (`Theme.GRID`),
stroked at `Layout.railPen` (~3 px, scaled to the screen) so sections read clearly at arm's length; only
the intensity ring track stays intentionally faint.

## Color

Everything that is not a verdict is one steel-blue hue, from the navy canvas to the near-white digits.
The weekly ring climbs three of its steps: a faint `LINE` track, `ACCENT` as the week's intensity minutes
fill it, and the whole ring in the lighter `ACCENT_HI` once the goal is met, in every mode. A met goal is
a state rather than a verdict, so brightness, not green, says it is done. Green and red appear only as
verdicts and as the watch's own low-battery warning; in quiet mode's default Words style only that
battery red remains.

While the ring fills it carries two marks. A bead, twice the ring's stroke, sits at the tip of the
progress in the arc's own `ACCENT`. A 4° notch marks "now" in the week (counted from the watch's first
day of the week), and always takes the opposite tone of the ring beneath it: a slice of bare track cut
out of the lit arc when you are ahead, a `MUTED` tick on the bare track when you are behind. It marks
where the week is, not how you are doing, and disappears once the goal is met.

| Token | Hex | Role on the face |
|---|---|---|
| `PAGE` | `#080e18` | canvas (always-on: `AOD_BG`, pure black) |
| `INK` | `#e8eef7` | time digits |
| `LINE` | `#1e242e` | ring track, at rest; the notch when you are ahead |
| `ACCENT` | `#7dabdd` | values, ring progress and its bead, phone dot; neutral training status, and every status and Body Battery in the Words style |
| `ACCENT_HI` | `#a7c8ee` | completed ring, pressed cell |
| `ACCENT_2` | `#628ab8` | seconds, always-on time |
| `ACCENT_DIM` | `#182434` | halo behind the phone-connected dot |
| `MUTED` | `#7f92a9` | date, labels, recovery hours, footer, battery %; the notch when you are behind; low readings in the Soft style |
| `GRID` | `#3f4b5a` | stats-panel rules |
| `BULL` | `#46bf94` | good verdict (training view, Soft style): Body Battery ≥ 80, Productive or Peaking, recovery Ready |
| `BEAR` | `#e5776c` | bad verdict in the training view; watch battery ≤ 15 % in every mode |

## The companion watch app

**Kern** is FanFace's companion watch app: a breathing pacer and focus timer that you can follow by
touch. Small taps on the wrist mark each breath in and the breath out stays silent, so a session works
with your eyes closed; the screen keeps to a slow steel-blue ring on the face's navy page, or stays
black in Dark, and the app itself draws no numbers. It shares FanFace's design system through the
FanDesign barrel, and it opens from the watch's app list or from the face with a touch and hold (see
[Highlights](#highlights)).

<p align="center">
  <img src="docs/companion-v1.png" alt="The companion app on the epix Pro (Gen 2) 47 mm in Breathe: a thin steel-blue ring around the word IN, on a navy page" width="360">
  <br>
  <em>Breathe, 2.6 s into a breath in (a frozen frame). Rendered by the Connect IQ simulator at the 47 mm
  display's native 416 × 416 px.</em>
</p>

- **Breathe**: paced breathing, 4 s in and 6 s out by default, for five minutes.
- **Brief**: the same breath for three minutes; START adds a minute.
- **Dark**: after a dimmed start card, soft taps on a black screen with no words, for ten minutes; the
  cue can be a tick-tock, one a second, instead of breath taps.
- **Minute**: six breaths in one minute, with strong taps you can feel while moving.
- **Note**: a noting exercise with no breathing cue; every 20 seconds a tap moves the word on screen
  through SEE, HEAR and FEEL.
- **Sit**: a plain timer: a muted dot appears for each minute, one soft tap marks ten minutes, and it
  runs until you press BACK, for an hour at most.

<table align="center">
  <tr>
    <td align="center"><img src="docs/companion-v1-start.png" alt="The start card: the mode name BREATHE in steel blue above the line SMALL · QUIET · NO EFFORT" width="300"></td>
    <td align="center"><img src="docs/companion-v1-left.png" alt="Brief while breathing out: the ring around OUT, and a thin grey arc at the edge showing the time left" width="300"></td>
  </tr>
  <tr>
    <td align="center"><em>Start card: the mode, for a few seconds before the first breath</em></td>
    <td align="center"><em>Brief: the time left (optional), shrinking clockwise from 12 o'clock</em></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/companion-v1-note.png" alt="Note: the single word HEAR, large and muted, alone on the page" width="300"></td>
    <td align="center"><img src="docs/companion-v1-sit.png" alt="Sit after twelve minutes: twelve small dots clockwise from 12 o'clock on a faint outer track" width="300"></td>
  </tr>
  <tr>
    <td align="center"><em>Note: one word at a time</em></td>
    <td align="center"><em>Sit: a dot for each whole minute</em></td>
  </tr>
</table>

Every screen but the settings menu, which keeps the watch's own look, is built from FanFace's tokens,
on its navy page or, in Dark and while the display is dimmed, on pure black. A thin steel-blue ring
grows with each breath in and shrinks with each breath out, between about half and two thirds of the
screen's width, eased so it never snaps, with IN or OUT at its center. The outer edge means time: an
optional arc shows the time left, shrinking clockwise from 12 o'clock, and Sit marks each whole minute
with a dot on a faint track. The one other mark there is a short arc beside the START button, on the
RESUME card and for a few seconds after Brief ends by itself. Apart from a caption you type for Sit,
nothing the app draws is a number or uses the bright INK tone, and Dark's session draws nothing at all:
the page stays black and the taps carry it.

**Controls.** The app opens on a start card that names the mode and starts the session by itself a few
seconds later. UP and DOWN change the mode before the first breath. During a session DOWN switches to a
lighter pattern and DOWN again to Note, START adds a minute in Brief and Dark (also just after they end),
and BACK ends the session. A session the system interrupts can be picked up within two minutes: the app
opens on RESUME, START continues from the breath it stopped in, and without START the same mode starts
afresh a few seconds later. The touchscreen does nothing on the app's own screens (its settings menu
scrolls as usual); everything is on the buttons.

**Settings** (Garmin Connect or the Connect IQ Store app → Kern): the mode at launch and the modes shown
(all six, or Breathe and Sit only), the breath pattern (4 · 6, 4 · 7, 4 · 8, 3 · 4.5, or a double inhale
with a long exhale), the cue in Brief and Dark, the length of Breathe, Brief, Dark and Note, tap strength
(Dark plays one step softer and Minute one step stronger), exhale taps, IN and OUT, a shrinking time-left
arc, and a caption for Sit, empty by default. Phone settings reach store and beta installs only. On the
watch, hold UP on the start card for the same settings except the lengths, the modes shown and the
caption; otherwise a sideloaded build uses its defaults (see
[Sideload to the watch](#sideload-to-the-watch)).

## Devices

`epix2pro47mm` (416×416, primary), `epix2pro42mm` (390), `epix2pro51mm` (454). Every coordinate is a
fraction of the screen size. Minimum API level 4.2.0 (Complications). Both apps target the same three
watches, and the FanDesign barrel lists all three.

## Project layout

```
manifest.xml, monkey.jungle, barrels.jungle
source/
  FanFaceApp.mc        entry point; returns [view, delegate]
  FanFaceView.mc       lifecycle + drawing (ring marks included); reads the settings
  FanFaceDelegate.mc   touch-and-hold on a rail cell -> native glance (the steps cell: the companion app)
  Metrics.mc           complication subscriptions, minute-gated pulls, fallbacks, week position, companion-app lookup
  Layout.mc            ratio-based coordinates and ring geometry
  Fmt.mc               formatting, bull/bear rules, and verdict styles (color, soft, words)
resources/
  drawables/           launcher icon (SVG port of the site's brand mark)
  settings/            app settings: quiet mode, quiet mode style, show seconds while awake
  strings/
companion/             the companion watch app: a second Connect IQ project (watch-app)
  manifest.xml, monkey.jungle, barrels.jungle
  source/
    CompanionApp.mc    entry point; publishes the link label; returns [view, delegate]
    SessionView.mc     lifecycle + drawing: cards, ring, words, dots, arc
    SessionDelegate.mc buttons -> engine; touch does nothing
    SettingsMenu.mc    the settings menu on the watch (hold UP on the start card)
    Engine.mc          state machine and session timeline, from measured time
    Scheduler.mc       the cue and frame timers; the only caller of Engine.pump
    Haptics.mc         signal -> vibration pattern at the chosen strength, never two at once
    Patterns.mc        modes, breath patterns, signals, and the words on screen
    Prefs.mc           reads the app settings into typed, clamped fields
    Resume.mc          the record that lets an interrupted session continue
    Host.mc            clock, timers, vibration and storage; frozen in preview builds
    Layout.mc          ratio-based coordinates for the two circles and the type
    EngineTest.mc      unit tests for the timeline (simulator only)
  resources/
    complications/     the private complication the face opens the app by
    drawables/         launcher and complication icons (SVG)
    settings/          app settings
    strings/           the app's name and labels, and the settings text
  preview/             README images: overlay jungle, frozen scenes, capture script
shared/FanDesign/      Monkey Barrel: Theme tokens, DIN fonts, the companion-app link labels
tools/
  FontGen.java         generates the bitmap fonts from the TTFs, or re-tunes existing ones (see below)
  preview/             real-size preview, README image capture and its shared simulator helpers,
                       preview-only sample data
docs/                  README images
GarminWatchFace.code-workspace   both projects as one VS Code workspace
```

## Shared design system: the FanDesign barrel

The color tokens, the DIN 1451 bitmap fonts, and the labels that link the face to its companion app live
in a Monkey Barrel at `shared/FanDesign/`, so both Connect IQ projects in this repo compile against the
same copy instead of a fork.

```
shared/FanDesign/
  manifest.xml          <iq:barrel module="FanDesign" version="2.0.0">
  monkey.jungle
  source/Theme.mc       FanDesign.Theme      color tokens
  source/Companion.mc   FanDesign.Companion  the labels the companion app publishes
  resources/fonts/      FanDesign.Rez.Fonts  DIN bitmap fonts by role (Time, Value, Sec, Head,
                                             Eyebrow, Label, Word), plus OFL.txt
```

FanFace depends on it in `manifest.xml` (`<iq:depends name="FanDesign" version="2.0.0"/>`) and in
`barrels.jungle`; the companion app does the same in `companion/manifest.xml` and
`companion/barrels.jungle`, whose path is `../shared/FanDesign/monkey.jungle`. The Monkey C extension
adds a project's `barrels.jungle` to every build automatically (Monkey C: Configure Monkey Barrel writes
an absolute path, so make it relative afterwards). Source files reach the tokens with
`import FanDesign;` (then `Theme.ACCENT`) and load fonts as `FanDesign.Rez.Fonts.TimeFont`.
Two couplings to keep in mind: the dependency pins the barrel's exact version, so bump it in every
dependent manifest at once, and the barrel's `<iq:products>` must list every device a dependent app
targets. Keep no local copy of `Theme.mc` (a project's own top-level `Theme` silently wins over the
barrel's), and write `FanDesign.Companion.LABEL` in full.

The face finds the companion app by those labels, because third-party complications report no type of
their own, and launches it with `Complications.exitTo`. A complication resource cannot reference a
barrel, so the app repeats the two labels as its own strings (`companion/resources/strings/strings.xml`),
and the two copies must match. The module is named for its role: the app's name appears only in those
labels and in the app's own name string. The complication is private, so the face sees it only when both
apps are signed with the same developer key.

## Build and run

Prerequisites: Connect IQ SDK (via the SDK Manager), the Monkey C VS Code extension, a JDK, and a developer key
(`Monkey C: Generate a Developer Key`; set `monkeyC.developerKeyPath` in your user settings).

- **Simulator:** press `F5` to run `Run FanFace (epix2pro47mm)`, or pick `Run FanFace (choose device)` in
  Run and Debug to choose another device.
- **Sideload:** build for your watch (the CLI lines below, or `Monkey C: Build for Device`), then copy
  the build over USB as described in [Sideload to the watch](#sideload-to-the-watch).
- **CLI:** pass `barrels.jungle` along with `monkey.jungle` (VS Code does this for you):

  ```
  monkeyc -f "monkey.jungle;barrels.jungle" -d epix2pro47mm -o bin/FanFace.prg -y <developer_key> -w -l 3
  monkeydo bin/FanFace.prg epix2pro47mm
  ```

- **Both projects in VS Code:** open `GarminWatchFace.code-workspace` (File → Open Workspace from File).
  It holds FanFace and the companion app as two folders; Run and Debug lists each project's
  configurations under its folder name, and builds are strict (`monkeyC.typeCheckLevel`).
- **Companion app in the simulator:** `Run Companion (epix2pro47mm)` or `Run Companion (choose device)`.
  To try the face's touch and hold, run `Run Complication Apps` and pick FanFace as the subscriber and
  the companion app as the publisher; the simulator then runs the face with the app beside it.
- **Companion app CLI**, from `companion/`:

  ```
  monkeyc -f "monkey.jungle;barrels.jungle" -d epix2pro47mm -o bin/Kern.prg -y <developer_key> -w -l 3
  monkeydo bin/Kern.prg epix2pro47mm
  monkeyc -f "monkey.jungle;barrels.jungle" -d epix2pro47mm -o bin/CompanionTest.prg -y <developer_key> -w -l 3 --unit-test
  monkeydo bin/CompanionTest.prg epix2pro47mm /t
  ```

  The last two lines build and run the unit tests in the simulator (`-t` instead of `/t` on macOS and
  Linux; in VS Code, `Monkey C: Run Tests` on the Companion folder).

## Sideload to the watch

A sideload is your own build, copied onto the watch over USB instead of installed from the Connect IQ
Store. The steps below are for Windows, where the watch appears as a media (MTP) device; macOS has
little support for MTP, so there you need an MTP file-transfer app.

1. **Find your watch's size.** Each case size is its own Connect IQ device, and current firmware may
   refuse a build made for another one. If you are not sure which you have, connect the watch as in
   step 3 and copy `GARMIN/GarminDevice.xml` to the computer, leaving the file on the watch as it is.
   The `<PartNumber>` inside `<Model>` is `006-B4312-00` for the 42 mm (`epix2pro42mm`), `006-B4313-00`
   for the 47 mm (`epix2pro47mm`) and `006-B4314-00` for the 51 mm (`epix2pro51mm`).
2. **Build both apps** with the first `monkeyc` line of each block in [Build and run](#build-and-run),
   with `-d` set to that device and the same developer key for both: the face can see the companion
   app's private complication only then. Current firmware rejects sideloads built with a Connect IQ SDK
   older than 7.4.3. These lines write `bin/FanFace.prg` and `companion/bin/Kern.prg`; sideload those,
   never the simulator's copy in `%TEMP%\com.garmin.connectiq\GARMIN\APPS\MEDIA`, which the watch can
   reject. In VS Code, `Monkey C: Build for Device` asks for the device and an output folder and names
   each file after its VS Code folder (`FanFace.prg` and `Companion.prg` in the workspace,
   `GarminWatchFace.prg` for the repo opened as one folder), so rename `Companion.prg` to `Kern.prg`,
   or `GarminWatchFace.prg` to `FanFace.prg`, before copying.
3. **Copy them to the watch.** Close Garmin Express, since only one program at a time can use the
   watch's connection, and plug in the watch. If it does not appear in File Explorer, hold MENU (UP)
   on the watch, select System → USB Mode, and check that it is set to MTP. Copy the two `.prg` files
   into `GARMIN/Apps` as `FanFace.prg` and `Kern.prg`, and leave the `.debug.xml` and `.json` files
   beside them on the computer. Keep each name to 8 characters before `.prg`: some watches are reported
   to cut longer names to 8, and a log or settings file added by hand must then use the cut name.
   Unplug the watch when the copy is done; it needs no eject.
4. **Let it install.** The watch installs the apps once it is unplugged and hides their `.prg` files,
   perhaps right after the copy, so they are gone from `GARMIN/Apps` the next time it is connected.
   That is normal, but a file the watch refuses disappears as well, so check on the watch itself.
5. **Choose the face.** From the watch face, hold MENU (UP), select Watch Face, press UP or DOWN to
   FanFace, press START, and select Apply.
6. **Open the companion app** from the watch's app list (START on the watch face). Until it has been
   opened once, the face's touch and hold on the steps cell may do nothing. Touch and hold also needs
   the touchscreen on (by default, hold DOWN and START to switch it) and the watch unlocked, and after
   sleep mode the watch may ignore touch until a button is pressed.

**Settings.** Phone settings reach store and beta installs only, so a sideloaded build runs on its
defaults; the companion app also has its own menu on the watch. To change the face's defaults, edit
`resources/settings/properties.xml` before building. For the companion app, a local overlay leaves
tracked files alone: create `companion/local.jungle` containing
`base.resourcePath = $(base.resourcePath);local`, put a `properties.xml` with the properties to change
in `companion/local/`, and build with `-f "monkey.jungle;barrels.jungle;local.jungle"`. Both paths are
git-ignored. The watch keeps an app's stored settings when a new build replaces it, so a changed
default (such as seconds, now off) reaches only a fresh install: uninstall the app (below), then copy
it again. Settings new to a build take their defaults right away.

**Updating.** Build again and copy the new `.prg` under the same name. The watch is reported to track an
app by its id and keep the file name it was first installed under, so keep to one name per app; to
change the name, uninstall the app first. If the watch keeps running the old build, uninstall it and
copy it again.

**Uninstalling.** For the face, switch to another watch face first: the watch will not remove the face
it is showing. Then use the IQ Store app in the watch's app list (Installed → the app → Uninstall, then
confirm with the tick) or Garmin Express (the watch → Apps → the X beside the app, then sync). Prefer
the watch: in 2025, Garmin Express syncs were reported to clear watch settings. The installed `.prg`
files are hidden, so they cannot be deleted by hand, and the Connect IQ Store app on the phone may not
list sideloads at all. Uninstalling also clears the app's stored settings, including changes made in
the companion app's own menu.

**When something goes wrong.** An app that never appears may have been built for another device or
with an SDK older than 7.4.3, copied from the simulator's folder, or stopped by the watch's limit on
installed Connect IQ apps. The watch logs crashes and failed signature checks in
`GARMIN/Apps/LOGS/CIQ_LOG.YML`, which is archived to `CIQ_LOG.BAK` once it passes 5 KB; other refusals
may leave no entry. A "Signature check failed" entry for an app that is missing means the watch refused
that file, and an IQ! icon in place of the face or app usually means it crashed. The CLI lines make
debug builds, which log the file and line of a crash; add `-r` for a smaller release build.

## Real-size preview

The simulator draws the watch several times larger than life, which hides how small text really is on
the 1.3-inch screen. `tools/preview/RealSizePreview.ps1` mirrors the simulator's display in a small
always-on-top window at its true physical size, using the monitor's real pixel density (from EDID).

- VS Code: **Terminal → Run Task → "FanFace: real-size preview (epix2pro47mm)"** (or the PNG snapshot task).
- CLI: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/preview/RealSizePreview.ps1 -Device epix2pro47mm`
- Keys: `Esc` close, `+` / `-` zoom, `1` real size, `2` double.
- Options: `-Ppi` to override the detected density, `-Out file.png` for a one-shot image,
  `-Region x,y,w,h` if auto-detection fails. Add devices to `tools/preview/devices.json`.

The display is located by the face's canvas color and the last good region is cached, so it keeps
working while the simulator shows the black always-on view. A monitor cannot match the watch's
~320 ppi, so the preview is a slightly softened but correctly sized approximation. The companion app
paints the same page, so the tool works for it too.

## README previews

The face's images in this README are the real face drawn by the Connect IQ simulator, not mockups.
`tools/preview/Capture-Previews.ps1` regenerates all of them in one run (also the VS Code task
"FanFace: capture README previews"):

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/preview/Capture-Previews.ps1
```

It builds the face with `tools/preview/preview.jungle` layered on top, which swaps live readings for
fixed sample data (`tools/preview/source/PreviewData.mc`; the clock and date stay live), loads one build
per scenario into the simulator, saves the simulator's own screen capture at native resolution, and
masks it to the round display. The images are listed in the script's `$scenarios` table; each combines
setting-override folders from `tools/preview/scenarios/` (the training view sets `quietMode` off, the
low day sets `previewDay`). The sample-data hook is compiled out of every normal build
(`base.excludeAnnotations = preview` in `monkey.jungle`), so it never reaches the watch.

Windows only. A run takes over the simulator: it closes the running app, opens a Save dialog every few
seconds while it waits, and clears FanFace's stored simulator settings when it is done. To publish new
images, pass `-Prefix preview-v5` (or bump its default), update the image links above, and delete the
old PNGs, so GitHub's image cache serves the new ones.

The companion app's images come from `companion/preview/Capture-Previews.ps1` (VS Code task
"Companion: capture README previews"), which uses the simulator helpers in `tools/preview/CiqSim.psm1`.
Each image is the real app opened in one mode and stopped at one moment: the preview build
(`companion/preview/preview.jungle`) runs the app to the scene's `previewAtMs` and holds it there, with
no timer, vibration or storage, so a capture is the same image on every run. Scenes live in
`companion/preview/scenarios/`, and the hook is compiled out of every normal build. Its prefix is
`companion-v1`, bumped the same way. Like the face's, a run takes over the simulator and clears this
app's stored simulator settings; FanFace's are left alone.

## Fonts

The whole face is set in **DIN 1451**, the German industrial / signage typeface, via **D-DIN** — a
faithful DIN 1451 revival under the SIL Open Font License 1.1 (github.com/amcchord/datto-d-din). The
`.fnt`/`.png` pairs in `shared/FanDesign/resources/fonts/` are generated from the D-DIN TTFs by
`tools/FontGen.java` (BMFont text format, coverage in RGB + alpha, tracking baked into `xadvance`). The
OFL text ships next to them in `OFL.txt`, and the generated files use the face name `FanFaceDIN`
(FontGen's `face=` option) so the derivative does not carry D-DIN's reserved font name.

Font ids in `fonts.xml` are **role-based** (`TimeFont`, `ValueFont`, `SecFont`, `HeadFont`, `EyebrowFont`,
`LabelFont`, `WordFont`), not typeface-based, so the typeface can be swapped in future by regenerating
these files without touching source. `EyebrowFont` is the head font letterspaced for small-caps lines such
as the date; tracking changes only advances, so its atlas is identical to the head font's. To regenerate
(needs `D-DIN.ttf` and `D-DIN-Bold.ttf`):

```
javac tools/FontGen.java -d tools/out
java -cp tools/out FontGen bmfont D-DIN.ttf      118 "0123456789:"     shared/FanDesign/resources/fonts/din_time    0 s1.2 center face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN-Bold.ttf  44 "0123456789,.%-K" shared/FanDesign/resources/fonts/din_value   0 tab  face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN.ttf       30 "0123456789"      shared/FanDesign/resources/fonts/din_sec     0 tab  face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN.ttf       26 "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.%-\u00b7\u2014 " shared/FanDesign/resources/fonts/din_head    1 center face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN.ttf       26 "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.%-\u00b7\u2014 " shared/FanDesign/resources/fonts/din_eyebrow 3 center face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN.ttf       24 "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.%-\u00b7\u2014 " shared/FanDesign/resources/fonts/din_label   2 tab center face=FanFaceDIN
java -cp tools/out FontGen bmfont D-DIN.ttf       56 "ABCDEFGHIJKLMNOPQRSTUVWXYZ " shared/FanDesign/resources/fonts/din_word    3 center face=FanFaceDIN
```

The middle dot and em dash are written `\u00b7\u2014`, which FontGen expands, so the commands survive any console code page.

`center` is case-sensitive punctuation: DIN sets `:` and `·` on the lowercase axis, so next to figures
and capitals they sit low; `center` moves each onto the figures' ink center, measured from the rendered
coverage, at any size. Letterspacing is set by role: head 1 px (the coach line already spans the panel),
label 2 px, word 3 px, eyebrow 3 px.

To re-tune an existing font without its TTF, `fnt` mode rewrites only the metadata (the atlas is
untouched): `center` as above, and `track=+n` to add n px to every advance. The result is the same as
generating with those options, so committed fonts stay reproducible:

```
java -cp tools/out FontGen fnt <font>.fnt <outBase> [center] [track=+n]
```

The trailing `tab` gives digits a uniform (centered) advance — tabular figures — so the per-second
seconds and the changing value/footer numbers never jitter with DIN's proportional design. Sizes are
tuned for the 1.3-inch screen: time figures ~84 px (Regular, lightly faux-bolded), rail values ~31 px, date and coach line ~18 px cap
height, labels and footer ~17 px. Calories show as the exact integer (`850`, `2345`); a day's burn stays
within four digits, which fits the rail cell. `WordFont` is large capitals (~39 px cap height, Regular,
3 px tracking) for one word alone on its screen, such as the companion app's mode names; FanFace never
loads it. Every character an app draws must be in the `filter` in `fonts.xml`, or it renders blank.

## License

MIT for the code (see `LICENSE`). The DIN 1451 typeface is D-DIN under the SIL Open Font License 1.1
(see `shared/FanDesign/resources/fonts/OFL.txt`); the generated bitmap fonts are a derivative distributed
under the same license.
