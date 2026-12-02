extends SceneTree
## Headless check of the autopilot on the test field: it will not turn on on the ground,
## P turns it on in the air and B turns it off; for 30 s it holds the height and heading it
## had, and gets back to them after a bump; a small stick move or a quick tap does not turn it off,
## holding the stick well over does, with an "Autopilot off" line; it never moves the throttle.
## Writes only to a temp folder (see SavePaths), never to the real settings.
## Run: godot --headless --path . --fixed-fps 120 -s tests/autopilot_check.gd

const HZ := 120

var _failed := false
var _t := 0
var _phase := "setup"
var _main: FlightMain
var _plane: Aircraft
var _auto: Autopilot
var _hud: FlightHud
var _mark := {}


func _initialize() -> void:
	FlightMain.world_path = FlightMain.TEST_FIELD
	FlightMain.show_controls = false
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_t += 1
	match _phase:
		"setup":
			if _t < 3:
				return false
			_plane = _main.get_node("Plane")
			_auto = _main.get_node("Autopilot")
			_hud = _main.get_node("FlightHud")
			_check(_plane.on_ground(), "the plane starts on the runway")
			_auto.toggle()
			_check(not _auto.on, "it will not turn on on the ground")
			_launch()
			_go("press_p")
		"press_p":
			if _t == 30:
				_key(KEY_P)
			if _t == 31:
				_check(_auto.on, "P turns it on in the air")
				_mark.height = _plane.altitude()
				_mark.heading = _plane.heading()
				_mark.throttle = _plane.throttle
				_go("hold")
		"hold":
			_mark.worst_h = maxf(_mark.get("worst_h", 0.0), absf(_plane.altitude() - _mark.height))
			_mark.worst_d = maxf(_mark.get("worst_d", 0.0),
					absf(wrapf(_plane.heading() - _mark.heading, -180.0, 180.0)))
			if _t == 2:
				_check(_hud.autopilot_text().begins_with("AUTOPILOT"), "the screen shows AUTOPILOT")
			if _t == 30 * HZ:
				_check(_auto.on, "it stays on for 30 s")
				_check(_mark.worst_h < 15.0, "holds the height within 15 m (worst %.1f m)" % _mark.worst_h)
				_check(_mark.worst_d < 3.0, "holds the heading within 3° (worst %.1f°)" % _mark.worst_d)
				_check(_plane.throttle == _mark.throttle, "never moves the throttle")
				# A gust: roll 30° right and turn the nose 20° off.
				_plane.global_basis = Basis(Vector3.UP, deg_to_rad(-20.0)) * _plane.global_basis \
						* Basis(Vector3.FORWARD, deg_to_rad(30.0))
				_go("bump")
		"bump":
			if _t == 20 * HZ:
				_check(_auto.on, "a bump does not turn it off")
				_check(absf(rad_to_deg(_plane.bank_angle())) < 5.0,
						"wings level again after a bump (%.1f°)" % rad_to_deg(_plane.bank_angle()))
				var off := absf(wrapf(_plane.heading() - _mark.heading, -180.0, 180.0))
				_check(off < 3.0, "back on the heading after a bump (%.1f° off)" % off)
				_check(absf(_plane.altitude() - _mark.height) < 20.0,
						"back near the height after a bump (%.1f m off)" % (_plane.altitude() - _mark.height))
				Input.action_press("fly_pitch_up", 0.3)
				_go("small")
		"small":
			if _t == HZ:
				_check(_auto.on, "a small stick move does not turn it off")
				Input.action_release("fly_pitch_up")
				Input.action_press("fly_roll_left", 1.0)
			if _t == HZ + 24:
				Input.action_release("fly_roll_left")
			if _t == 2 * HZ:
				_check(_auto.on, "a quick tap of full stick (0.2 s) does not turn it off")
				Input.action_press("fly_roll_left", 1.0)
				_go("hard")
		"hard":
			if _t == HZ:
				Input.action_release("fly_roll_left")
				_check(not _auto.on, "holding full stick for 1 s turns it off")
				_check(_hud.autopilot_text().begins_with("Autopilot off"),
						"the screen says Autopilot off (%s)" % _hud.autopilot_text())
				_launch()
				_go("pad_on")
		"pad_on":
			if _t == 30:
				_key(KEY_P)
			if _t == 31:
				_check(_auto.on, "on again")
				_pad(JOY_BUTTON_B)
			if _t == 32:
				_check(not _auto.on, "the B button turns it off")
				_auto.turn_on()
				_plane.place_at(Transform3D(Basis.IDENTITY, Vector3(0, 600, 0)))
				_go("done")
		"done":
			if _t == 3:
				_check(not _auto.on, "placing the plane (reset) turns it off")
			if _t == 5:
				_remove_dir(SavePaths.test_dir())
				_main.free()
				print("AUTOPILOT CHECK " + ("FAILED" if _failed else "PASSED"))
				quit(1 if _failed else 0)
				return true
	return false


func _launch() -> void:
	_plane.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 600, 0))
	_plane.linear_velocity = Vector3(0, 0, -45)
	_plane.angular_velocity = Vector3.ZERO
	_plane.throttle = 0.7
	_plane.engine_level = 0.7
	_main.get_node("Pilot").stick = Vector2.ZERO


func _go(phase: String) -> void:
	_phase = phase
	_t = 0
	_mark = _mark if phase in ["hold", "bump", "small", "hard"] else {}


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key)
	var up := key.duplicate()
	up.pressed = false
	root.push_input(up)


func _pad(button: JoyButton) -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = button
	pad.pressed = true
	root.push_input(pad)
	var up := pad.duplicate()
	up.pressed = false
	root.push_input(up)


func _remove_dir(dir: String) -> void:
	if not dir.begins_with(OS.get_temp_dir()) or not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
