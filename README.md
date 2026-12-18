# CineCam

A World of Warcraft (Retail, 12.x Midnight) addon for filming smooth, repeatable
camera moves for YouTube: orbits, rail slides, tilts, dolly zooms and combinations
of them, with a countdown, an automatically hidden UI, letterbox bars, and a
return to the start position for retakes.

## Install

Copy (or symlink) the `CineCam` folder into your AddOns folder:

```
<World of Warcraft>/_retail_/Interface/AddOns/CineCam/CineCam.toc
```

Then restart the game or type `/reload`. Open the panel with `/cine`, from the
addon button on the minimap, or with a keybind.

## Your first shot

1. Stand your character somewhere pretty and frame the camera roughly.
2. `/cine`, pick **Orbit 360** in the preset list.
3. Start recording (OBS etc.), then press **Play shot**.
4. The UI fades out, a 3-2-1 countdown runs, the camera circles your character
   once with a soft start and stop, holds the last frame for a moment, and then
   everything comes back. Cut the countdown off in your editor.

Press **Stop** (or the Stop keybind) at any time to cancel.

## What a shot is

Every shot moves several tracks at the same time, over one duration and one
easing curve:

| Track | What it does | Values |
|---|---|---|
| **Orbit** | circles around the character | degrees, `+` right, `-` left; 360 = full circle |
| **Tilt** | moves the camera up or down around the character | degrees, `-` rises and looks down, `+` sinks and looks up |
| **Zoom from / to** | camera distance (dolly in / out) | yards, 0 to 39; "current" = keep whatever it is |
| **Slide from / to** | sideways rail move, left to right | about -10 to 10; -4 → 4 is a nice rail move |

**Easing** decides how the move speeds up and slows down. *Ease in-out (soft)*
looks like a real camera operator and is the default. Use *Linear* for loops.

Orbit and tilt are relative to where the camera is when the take starts. Zoom and
slide "from" values are absolute, and the camera is put there during the countdown.

### Presets

Orbit 360 · Turntable (loop) · Half orbit reveal · Slide left to right ·
Slide right to left · Arc slide · Push in · Pull-back reveal · Crane up ·
Crane down · Hero low angle · Spiral out · Spiral in · Sky tilt ·
Slow drift (B-roll) · Hold

Change any slider, type a name and press **Save** to make your own. **Reverse**
plays a move backwards; **Capture camera** takes the current zoom and slide as
the start values.

## Takes

| Option | Effect |
|---|---|
| Countdown | seconds before the move starts (time to hit record) |
| Hold at end | keeps the final frame still before the UI returns |
| Hide the UI | fades the whole interface out for the take, in combat too, and hides the minimap, whose icons ignore the fade. A take that starts in combat may have to leave the minimap up. |
| Clean world | hides names, nameplates, combat text and chat bubbles |
| Steady cam | turns off ActionCam head bobbing and target focus |
| Return to start | puts the camera back where the take started |
| Loop | repeats the shot or sequence until you press Stop |
| Start from marked position | every take first jumps to the position saved with **Mark** |
| Pause DynamicCam | switches DynamicCam off for the take and back on afterwards |
| Letterbox | black cinema bars (1.85, 2.00, 2.39, 2.76 : 1), recorded with the video |

**Identical retakes:** frame the start by hand, press **Mark**. Every take now
starts from exactly that angle and distance.

## Sequences

Chain presets into one continuous take: pick a preset, press **+ Add shot**, repeat,
then **Play sequence**. Leave "Zoom from" and "Slide from" on *current* in later
shots for one smooth move; a fixed start value makes the camera jump there.

## Manual control

Under *Options > Keybindings > CineCam* you can bind hold-to-move keys for orbit,
rise/sink, dolly in/out and slide left/right. They start and stop smoothly, the
speed is set with **Manual move speed**, and they also work during a take, on top
of the planned move.

**Clean screen** (keybind or `/cine clean`) turns on the recording setup (hidden UI,
letterbox, steady cam) without a planned move, for filming with the manual keys.
Press it again or press Stop to bring everything back.

## Commands

```
/cine                       open or close the panel
/cine play [preset]         play the current shot or a preset by name
/cine seq                   play the sequence
/cine stop                  stop everything
/cine mark                  mark the start position
/cine clean                 clean screen on / off
/cine list                  list presets
/cine letterbox 2.39        off | 1.85 | 2.00 | 2.39 | 2.76
/cine test                  slow 360 orbit to check the calibration
/cine calibrate yaw 1.02    fix an orbit that over/undershoots (also: pitch)
/cine invert pitch          flip a direction (also: yaw)
/cine resetpresets          bring back the built-in presets
/cine restore               put camera/display settings back right now
```

Macros can call it directly, for example `/run CineCam.Director:PlayPreset("Spiral out")`.

## First-time check

WoW can't report the camera's angle to addons, so CineCam counts the degrees it
has turned. Two things to check once:

- **`/cine test`** turns a full circle in 30 seconds. The camera should end
  exactly where it started. If it stops short, `/cine calibrate yaw 1.03`; if it
  overshoots, `/cine calibrate yaw 0.97`.
- **Crane up** should raise the camera and look down. If it goes the other way,
  type `/cine invert pitch`.

## Tips for YouTube footage

- Long, slow moves look the most cinematic: 15 to 40 seconds for an orbit.
- Don't touch the mouse during a take: dragging the camera adds to the move.
- Record at 60 fps, and turn your graphics up (view distance especially) for
  landscape shots.
- Make the camera zoom out all the way first: `/console cameraDistanceMaxZoomFactor 2.6`.
- Walls and trees push the camera in. Film in open spaces or orbit closer.
- WoW stops the tilt at straight up and straight down; a bigger tilt simply ends there.

## Safety of your settings

Every setting CineCam changes for a take (UI, names, nameplates, camera options,
the motion-sickness "Keep Character Centered" option during slides) is written
to the saved variables before it is changed. It is restored when the take ends,
and if the game crashes or you `/reload` mid-take, it is restored at the next
login. `/cine restore` does it by hand.

Camera views 4 and 5 are used for *Return to start* and *Mark*. If you use WoW's
own Save View keybinds for those two slots, they will be overwritten.

## Development

`tests/sim.lua` fakes the WoW camera API and runs real takes frame by frame with
jittery frame times. It checks the moves, sequences, manual keys, clean screen,
settings restore, the panel and the slash commands:

```
lua5.1 tests/sim.lua CineCam
```
