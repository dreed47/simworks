class_name FlightCamera
extends "res://camera/chase_camera.gd"
## The flying game's camera: the chase view from behind, or the pilot's seat in the
## cockpit. C or D-pad right switches between them. In the cockpit the view shakes a
## little while the wing is stalled, as a warning.

## Field of view in the cockpit, in degrees: wide enough to see the panel and out ahead.
const COCKPIT_FOV := 80.0
## Shake size in a stall, in m, and how fast it shakes.
const SHAKE := 0.012
const SHAKE_SPEED := 40.0

var cockpit := false

var _chase_fov := 75.0
var _time := 0.0


func _ready() -> void:
	super._ready()
	_chase_fov = fov


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flight_view"):
		toggle_view()


## Switches between the chase view and the pilot's seat.
func toggle_view() -> void:
	set_cockpit(not cockpit)


func set_cockpit(on: bool) -> void:
	cockpit = on
	var look := _look()
	if look != null:
		look.set_cockpit_view(on)
	fov = COCKPIT_FOV if on else _chase_fov
	if on:
		# Placed every drawn frame from the plane's smoothed position, so no smoothing here.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_sit()
	else:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		global_position = _wanted_position()
		look_at(target.global_position + Vector3.UP * look_height)
		reset_physics_interpolation()


func _process(delta: float) -> void:
	if cockpit:
		_time += delta
		_sit()


func _physics_process(delta: float) -> void:
	if not cockpit:
		super._physics_process(delta)


## Puts the camera at the pilot's eyes, shaking a little in a stall.
func _sit() -> void:
	if target == null:
		return
	var eye := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(Cockpit.EYE_TILT)), Cockpit.EYE)
	var plane := target as Aircraft
	if plane != null and plane.is_stalled():
		eye.origin += Vector3(sin(_time * SHAKE_SPEED), cos(_time * SHAKE_SPEED * 1.3), 0) * SHAKE
	global_transform = target.get_global_transform_interpolated() * eye


func _look() -> PlaneLook:
	return target.get_node_or_null("Look") as PlaneLook if target != null else null
