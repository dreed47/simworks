extends SceneTree
## Headless check of the playable flight scene: it loads with the plane on the runway, the
## pilot turns gamepad and keyboard actions into control movements, the throttle lever stays
## where it is left, the readout shows numbers, and reset puts the plane back. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/flight_scene_check.gd

var _failed := false
var _ticks := 0
var _main: FlightMain
var _plane: Aircraft


func _initialize() -> void:
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks == 1:
		_plane = _main.get_node("Plane")
	elif _ticks == 240:
		_check(_plane.wheels_down == [true, true, true], "plane sits on the runway")
		Input.action_press("fly_pitch_up")
		Input.action_press("fly_roll_right")
		Input.action_press("fly_throttle_up")
	elif _ticks == 360:
		_check(_plane.elevator > 0.99, "stick back raises the elevator (%.2f)" % _plane.elevator)
		_check(_plane.aileron > 0.99, "stick right moves the ailerons (%.2f)" % _plane.aileron)
		_check(_plane.rudder > 0.99, "on the ground the stick steers the nose wheel too")
		_check(absf(_plane.throttle - 0.5) < 0.05, "throttle rises half way in 1 s (%.2f)" % _plane.throttle)
		Input.action_release("fly_pitch_up")
		Input.action_release("fly_roll_right")
		Input.action_release("fly_throttle_up")
	elif _ticks == 480:
		_check(absf(_plane.elevator) < 0.01, "stick centres when let go")
		_check(absf(_plane.throttle - 0.5) < 0.05, "throttle stays where it was left")
		var text: String = _main.get_node("FlightHud").readout_text()
		_check(text.contains("kt") and text.contains("ft"), "readout shows speed and height")
		_check(not text.contains("Brake"), "readout has no brake line with the brake off")
		_plane.brake = 1.0
		_check(_main.get_node("FlightHud").readout_text().contains("Brake      ON"), "readout shows the brake on")
		_plane.brake = 0.0
		_check(_plane.air_speed() > 1.0, "plane rolls with power on")
		Input.action_press("reset_car")
	elif _ticks == 482:
		Input.action_release("reset_car")
	elif _ticks == 600:
		var spawn: Vector3 = _main.get_node("World/Spawn").global_position
		_check(_plane.global_position.distance_to(spawn) < 0.3, "reset puts it back at the start")
		_check(_plane.throttle == 0.0, "reset closes the throttle")
		_main.free()
		print("FLIGHT SCENE CHECK " + ("FAILED" if _failed else "PASSED"))
		quit(1 if _failed else 0)
		return true
	return false


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
