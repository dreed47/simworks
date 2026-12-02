extends SceneTree
## Headless check of the cockpit view on the test field: the game starts in the chase view,
## C and D-pad right switch to the pilot's seat and back, the camera then sits at the pilot's
## eyes inside the cabin, the panel draws only in the cockpit, the dials read the plane's
## numbers, and the yokes follow the stick. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/cockpit_check.gd

var _failed := false
var _ticks := 0
var _main: FlightMain


func _initialize() -> void:
	FlightMain.world_path = FlightMain.TEST_FIELD
	FlightMain.show_controls = false
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_ticks += 1
	if _ticks < 3:
		return false
	var camera := _main.get_node("ChaseCamera") as FlightCamera
	var plane := _main.get_node("Plane") as Aircraft
	var look := plane.get_node("Look") as PlaneLook
	if _ticks == 3:
		_check(camera != null and not camera.cockpit, "the game starts in the chase view")
		_check(not look.cockpit.is_active(), "the panel does not draw in the chase view")
		root.push_input(_key(KEY_C))
		return false
	if _ticks == 4:
		_check(camera.cockpit and look.is_cockpit_view(), "C switches to the cockpit")
		_check(look.cockpit.is_active(), "the panel draws in the cockpit")
		var eye := plane.global_transform * Cockpit.EYE
		_check(camera.global_position.distance_to(eye) < 0.05, "the camera sits at the pilot's eyes")
		var forward := -camera.global_basis.z
		_check(forward.dot(-plane.global_basis.z) > 0.98, "the pilot looks out over the nose")
		_check(not look._blades[0].visible and look._prop_disc.visible,
			"the blades give way to a faint disc")
		_check(look._outside_only.all(func(n: Node3D) -> bool: return not n.visible),
			"the glass and outside cowl hide from the pilot's seat")
		_check_dials(look.cockpit.gauges, plane)
		_check_yokes(look.cockpit)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_RIGHT
		pad.pressed = true
		root.push_input(pad)
		return false
	_check(not camera.cockpit and not look.is_cockpit_view() and not look.cockpit.is_active(),
		"D-pad right switches back to the chase view")
	_check(camera.global_position.distance_to(plane.global_position) > 10.0,
		"the chase camera is back behind the plane")
	_check(look._blades[0].visible and not look._prop_disc.visible, "the blades show again")
	_check(look._outside_only.all(func(n: Node3D) -> bool: return n.visible),
		"the glass and cowl show again outside")
	_main.free()
	print("COCKPIT CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _check_dials(gauges: PanelGauges, plane: Aircraft) -> void:
	_check(gauges != null and gauges.plane == plane, "the dials read this plane")
	_check(gauges.size == Vector2(PanelGauges.PICTURE), "the dials fill the panel picture")


func _check_yokes(cockpit: Cockpit) -> void:
	_check(cockpit.yokes.size() == 2, "two yokes")
	var base: float = cockpit.yokes[0].get_meta("base_z")
	cockpit.show_controls(1.0, 0.0)
	_check(is_equal_approx(cockpit.yokes[0].position.z, base + Cockpit.YOKE_TRAVEL),
		"stick back pulls the yoke toward the pilot")
	cockpit.show_controls(0.0, 1.0)
	_check(cockpit.yokes[0].rotation.z < -0.5, "stick right turns the yoke right")
	cockpit.show_controls(0.0, 0.0)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_failed = true
