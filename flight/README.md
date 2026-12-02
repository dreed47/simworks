# Flight

The flight game. Early: one plane, one flat field with a runway. Run the game and pick Fly,
or skip the menu:

```sh
godot --path . res://flight/flight_main.tscn
```

## The plane

A small four-seat high-wing trainer, close to a Cessna 172. `plane.gd` works out lift, drag, side force and turning moments from textbook coefficients, adds propeller thrust and gravity, and puts the plane on three sprung wheels. All numbers are in `plane_setup.gd`.

What it does, as checked by `tests/flight_check.gd`:

| | Plane | Real trainer |
|-|-|-|
| Lifts off | about 54 kt after about 200 m | 55 kt, 230-290 m |
| Best climb | about 850 ft/min at 74 kt | 730 ft/min |
| Top speed, level | about 113 kt | 120 kt |
| Stall, power off | about 48 kt | 48 kt |

## Controls

| | Gamepad | Keyboard |
|-|-|-|
| Nose up / down | Left stick back / forward | Down / Up arrow |
| Roll left / right | Left stick left / right | Left / Right arrow |
| Rudder | Right stick left / right | A / D |
| Throttle more / less | RT / LT (hold) | W / S (hold) |
| Brakes | A | Space |
| Back to the runway | Y | R |
| Autopilot on / off | B | P |
| Cockpit / chase view | D-pad right | C |
| Sky-path rings on / off | D-pad up | L |
| Sound on / off | D-pad down | M |
| Map on / off | D-pad left | N |
| Numbers on / off | | F3 |
| Controls card | X | H |
| Pause | Menu (Start) | Esc |
| Main menu (while paused) | Y | Backspace |

Nose up is stick back or the Down arrow, as in a real plane. On the ground the stick also steers the nose wheel. The throttle stays where you leave it.

## Autopilot

P or B holds the height and heading you have when you press it. You keep the throttle, so set the speed yourself. Holding the stick well over for a moment, a stall, or touching down turns it off; a quick nudge does not with a two-note tone. `autopilot.gd`.

## Help levels

Same four levels as driving. Pause (Esc or Start), then press up or down to change. Starts at Noob.

| Level | Help |
|-|-|
| Noob | Let go of the stick and the wings level and the nose holds steady. Bank stops at 45°. You can't stall. Stall horn. Sky path. |
| Novice | Wings level and nose hold. Stall horn. Sky path. |
| Experienced | Stall horn only. |
| Expert | No help. |

The sky path is big rings: take off, fly a loop west of the field, then line up and land. The next ring is orange. The top of the screen says which ring is next. Back to the runway starts the path again.

The red STALL sign shows at every level. The level is kept in `user://settings.cfg` under `[flight]`. Code: `flight_aids.gd`, `sky_path.gd`, `stall_horn.gd`.

## Take off

1. Hold RT or W until throttle shows 100 %.
2. Keep straight with small stick moves left or right.
3. At about 55 kt, pull the stick gently back. The nose rises and the plane lifts off.
4. Hold the nose a little above the horizon. Speed about 75 kt climbs best.

## Checks

```sh
godot --headless --path . --fixed-fps 120 -s tests/flight_check.gd        # flight model
godot --headless --path . --fixed-fps 120 -s tests/flight_scene_check.gd  # controls and readout
godot --headless --path . --fixed-fps 120 -s tests/flight_aids_check.gd   # help levels and sky path
```

Set `FLIGHT_TRACE=1` to print speed, height and angles every second of `flight_check.gd`.

`Plane` is a built-in Godot type, so the plane's class is `Aircraft`.
