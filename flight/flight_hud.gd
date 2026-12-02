class_name FlightHud
extends CanvasLayer
## Large, plain flight numbers in the bottom-left corner: speed, height, climb, throttle,
## heading, and a red STALL warning. At the top, which sky-path ring to fly through next.
## F3 hides and shows the numbers.

const KNOTS := 1.94384
const FEET := 3.28084

@export var plane: Aircraft
## Optional.
@export var sky_path: SkyPath

var _readout: Label
var _stall: Label
var _path: Label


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
	hint.text = "Esc or Start: pause and main menu\nH or X: controls"
	hint.offset_left = 30
	hint.offset_top = 20
	_path = _label(34, Color(1.0, 0.7, 0.3))
	_path.anchor_left = 0.5
	_path.anchor_right = 0.5
	_path.offset_left = -300
	_path.offset_right = 300
	_path.offset_top = 20
	_path.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("toggle_readout"):
		toggle_readout()
	if plane == null:
		return
	_readout.text = readout_text()
	_stall.visible = plane.is_stalled()
	_path.text = "" if sky_path == null else sky_path.status_text()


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
