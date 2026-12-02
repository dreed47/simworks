class_name FlightHud
extends CanvasLayer
## Large, plain flight numbers in the bottom-left corner: speed, height, climb, throttle,
## heading, and a red STALL warning. At the top, which sky-path ring to fly through next.
## F3 hides and shows the numbers. A green line shows while the autopilot is on, and says
## for a few seconds when it lets go.

const KNOTS := 1.94384
const FEET := 3.28084

@export var plane: Aircraft
## Optional.
@export var sky_path: SkyPath
## Optional.
@export var autopilot: Autopilot

## How long the "Autopilot off" line stays, in s.
const NOTICE_TIME := 3.0

var _readout: Label
var _stall: Label
var _path: Label
var _autopilot: Label
var _notice_left := 0.0


func _ready() -> void:
	_readout = _label(30, Color.WHITE)
	_readout.anchor_top = 1.0
	_readout.anchor_bottom = 1.0
	_readout.offset_left = 30
	_readout.offset_top = -300
	_stall = _label(64, Color(1.0, 0.2, 0.15))
	_stall.text = "STALL"
	_stall.anchor_left = 0.5
	_stall.anchor_right = 0.5
	_stall.offset_left = -100
	_stall.offset_top = 120
	_stall.visible = false
	var hint := _label(22, Color(1, 1, 1, 0.8))
	hint.text = "Esc or Start: pause and main menu\nH or X: controls\nP or B: autopilot"
	hint.offset_left = 30
	hint.offset_top = 20
	_path = _label(34, Color(1.0, 0.7, 0.3))
	_path.anchor_left = 0.5
	_path.anchor_right = 0.5
	_path.offset_left = -300
	_path.offset_right = 300
	_path.offset_top = 20
	_path.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_autopilot = _label(34, Color(0.45, 1.0, 0.5))
	_autopilot.anchor_left = 0.5
	_autopilot.anchor_right = 0.5
	_autopilot.offset_left = -300
	_autopilot.offset_right = 300
	_autopilot.offset_top = 64
	_autopilot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if autopilot != null:
		autopilot.changed.connect(_on_autopilot)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_readout"):
		toggle_readout()
	_notice_left = maxf(0.0, _notice_left - delta)
	if autopilot != null and autopilot.on:
		_autopilot.text = autopilot.status_text()
	elif _notice_left == 0.0:
		_autopilot.text = ""
	if plane == null:
		return
	_readout.text = readout_text()
	_stall.visible = plane.is_stalled()
	_path.text = "" if sky_path == null else sky_path.status_text()


## The autopilot line: what it holds while on, or why it is off for a few seconds.
func autopilot_text() -> String:
	return _autopilot.text


func _on_autopilot(on: bool, why: String) -> void:
	if on:
		return
	if why == "fly first":
		_autopilot.text = "Autopilot: take off first"
	else:
		_autopilot.text = "Autopilot off" + ("" if why == "" else " (%s)" % why)
	_notice_left = NOTICE_TIME


func toggle_readout() -> void:
	_readout.visible = not _readout.visible


func readout_shown() -> bool:
	return _readout.visible


func readout_text() -> String:
	var climb := plane.linear_velocity.y * FEET * 60.0
	return "Speed     %3d kt\nHeight   %4d ft\nClimb   %+5d ft/min\nThrottle  %3d %%\nHeading   %03d°" % [
		roundi(plane.air_speed() * KNOTS), roundi(maxf(0.0, plane.altitude() - 1.2) * FEET),
		roundi(climb / 10.0) * 10, roundi(plane.throttle * 100.0), roundi(plane.heading()) % 360] \
		+ ("\nBrake      ON" if plane.brake > 0.05 else "")


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	add_child(label)
	return label
