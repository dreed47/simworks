extends SceneTree
## Headless check of the flying help levels: the level saves to a temp file and changes from
## the pause screen; at Noob full back stick never stalls, bank stops near 45° and the horn
## stays quiet; at Novice the wings level themselves and the nose holds when you let go, and
## the horn sounds near a stall; at Expert full back stick does stall; the sky path counts
## rings flown through in order and starts again on reset.
## Writes only to a temp folder (see SavePaths), never to the real settings.
## Run: godot --headless --path . --fixed-fps 120 -s tests/flight_aids_check.gd

const HZ := 120

var _failed := false
var _ticks := 0
var _t := 0
var _phase := "setup"
var _main: FlightMain
var _plane: Aircraft
var _aids: FlightAids
var _mark := {}


func _initialize() -> void:
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	_t += 1
	match _phase:
		"setup":
			_plane = _main.get_node("Plane")
			_aids = _main.get_node("FlightAids")
			_check_levels()
			_aids.set_level(FlightAids.NOOB)
			_check_path()
			_launch()
			Input.action_press("fly_pitch_up")
			_go("noob_pull")
		"noob_pull":
			_mark.max_aoa = maxf(_mark.get("max_aoa", 0.0), _plane.angle_of_attack)
			if _plane.is_stalled():
				_mark.stalled = true
			if _aids.horn_on:
				_mark.horn = true
			if _t == 10 * HZ:
				Input.action_release("fly_pitch_up")
				_check(not _mark.has("stalled"), "Noob: 10 s of full back stick never stalls (most %.1f°)"
						% rad_to_deg(_mark.max_aoa))
				_check(not _mark.has("horn"), "Noob: horn stays quiet")
				_launch()
				Input.action_press("fly_roll_right")
				_go("noob_bank")
		"noob_bank":
			_mark.max_bank = maxf(_mark.get("max_bank", 0.0), rad_to_deg(_plane.bank_angle()))
			if _t == 6 * HZ:
				Input.action_release("fly_roll_right")
				_check(_mark.max_bank > 35.0 and _mark.max_bank < 52.0,
						"Noob: full right stick banks to about 45° (%.0f°)" % _mark.max_bank)
				_aids.set_level(FlightAids.NOVICE)
				_launch()
				Input.action_press("fly_roll_right")
				_go("novice_roll")
		"novice_roll":
			if _t == int(1.2 * HZ):
				Input.action_release("fly_roll_right")
				_mark.bank = rad_to_deg(_plane.bank_angle())
			if _t == int(1.5 * HZ):
				_mark.pitch = _aids.pitch_target
			if _t == 8 * HZ:
				_check(_mark.bank > 20.0, "Novice: stick right banks the plane (%.0f°)" % _mark.bank)
				var bank := rad_to_deg(_plane.bank_angle())
				_check(absf(bank) < 5.0, "Novice: wings level after you let go (%.1f°)" % bank)
				var drift := rad_to_deg(absf(_plane.pitch_angle() - _mark.pitch))
				_check(drift < 3.0, "Novice: nose holds steady (moved %.1f°)" % drift)
				_launch()
				Input.action_press("fly_pitch_up")
				_go("novice_pull")
		"novice_pull":
			if _aids.horn_on:
				_mark.horn = true
			if _t == 6 * HZ:
				Input.action_release("fly_pitch_up")
				_check(_mark.has("horn"), "Novice: horn sounds near the stall")
				_aids.set_level(FlightAids.EXPERT)
				_launch()
				Input.action_press("fly_pitch_up")
				_go("expert_pull")
		"expert_pull":
			if _plane.is_stalled():
				_mark.stalled = true
			if _t == 6 * HZ:
				Input.action_release("fly_pitch_up")
				_check(_mark.has("stalled"), "Expert: full back stick does stall (no guard)")
				_check(not _main.get_node("SkyPath").visible, "Expert: no sky path")
				_main.free()
				_remove_dir(SavePaths.test_dir())
				print("FLIGHT AIDS CHECK " + ("FAILED" if _failed else "PASSED"))
				quit(1 if _failed else 0)
				return true
	return false


func _check_levels() -> void:
	var path := SavePaths.safe(_aids.settings_path)
	_check(path.begins_with(SavePaths.test_dir()), "level file is in the temp folder (%s)" % path)
	_check(_aids.level == FlightAids.NOOB, "flying starts at Noob")
	_check(_main.get_node("SkyPath").visible, "Noob shows the sky path")
	var pause: FlightPause = _main.get_node("FlightPause")
	pause.open()
	_key(KEY_DOWN)
	_check(_aids.level == FlightAids.NOVICE, "down on the pause screen picks Novice")
	_check(pause._text.text.contains("Novice"), "pause screen shows the level")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_check(_aids.level == FlightAids.EXPERT, "down stops at Expert")
	_check(not _main.get_node("SkyPath").visible, "Expert hides the sky path")
	_key(KEY_UP)
	_check(_aids.level == FlightAids.EXPERIENCED, "up picks an easier level")
	_check(_aids.load_level() == FlightAids.EXPERIENCED, "level is saved")
	var file := ConfigFile.new()
	file.load(path)
	_check(file.get_value("flight", "level", -1) == FlightAids.EXPERIENCED, "saved under [flight]")
	pause.close()


func _check_path() -> void:
	var sky: SkyPath = _main.get_node("SkyPath")
	_check(sky.status_text() == "Fly through ring 1 of %d" % SkyPath.POINTS.size(), "path asks for ring 1")
	sky.track(SkyPath.POINTS[1] + Vector3(0, 0, 50))
	sky.track(SkyPath.POINTS[1] + Vector3(0, 0, -50))
	_check(sky.next == 0, "flying through a later ring does not count")
	sky.track(SkyPath.POINTS[0] + Vector3(100, 0, 20))
	sky.track(SkyPath.POINTS[0] + Vector3(100, 0, -20))
	_check(sky.next == 0, "passing far beside a ring does not count")
	for i in SkyPath.POINTS.size():
		var before := Vector3(0, 0, 470) if i == 0 else SkyPath.POINTS[i - 1]
		var along := (SkyPath.POINTS[i] - before).normalized()
		sky.track(SkyPath.POINTS[i] - along * 5.0 + Vector3(0, 8, 0))
		sky.track(SkyPath.POINTS[i] + along * 5.0 + Vector3(0, 8, 0))
		if sky.next != i + 1:
			break
	_check(sky.done(), "flying through every ring in order finishes the path (%d)" % sky.next)
	_check(sky.status_text().contains("done"), "HUD says the path is done")
	sky.restart()
	_check(sky.next == 0, "path starts again")


## Puts the plane in the air, level, flying north at 40 m/s with some power.
func _launch() -> void:
	_t = 0
	_mark = {}
	_plane.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 600, 0))
	_plane.linear_velocity = Vector3(0, 0, -40)
	_plane.angular_velocity = Vector3.ZERO
	_plane.throttle = 0.6
	_plane.engine_level = 0.6
	_main.get_node("Pilot").stick = Vector2.ZERO
	_aids.holding_pitch = false


func _go(phase: String) -> void:
	_phase = phase
	_t = 0


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key)


func _remove_dir(dir: String) -> void:
	if not dir.begins_with(OS.get_temp_dir()):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
