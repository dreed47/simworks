extends SceneTree
## Headless check of the flying extras on the test field: the controls card stays closed when
## a test loads the game, H and X open it but Esc does not (Esc is the pause screen), it
## pauses while open and stays shut under the pause screen; the map shows the runway and the
## rings and keeps the plane's arrow inside its box; F3 hides the numbers; L and D-pad up turn
## the rings on and off. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/flight_controls_check.gd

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
	_check_card()
	_check_map()
	_check_readout()
	_check_rings()
	_main.free()
	print("FLIGHT CONTROLS CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _check_card() -> void:
	var card := _main.get_node("FlightControlsCard") as FlightControlsCard
	var pause := _main.get_node("FlightPause") as FlightPause
	_check(card != null and not card.is_open() and not paused, "loading the game directly leaves the card closed")
	FlightMain.show_controls = true
	_check(card._starts_open(), "the card opens at the start of a flight from the menu")
	FlightMain.show_controls = false
	var h := _key(KEY_H)
	var x := InputEventJoypadButton.new()
	x.button_index = JOY_BUTTON_X
	x.pressed = true
	_check(card.wants_open(h) and card.wants_open(x), "H and X open the card")
	_check(not card.wants_open(_key(KEY_ESCAPE)), "Esc does not open the card")
	root.push_input(h)
	_check(card.is_open() and paused and not pause.is_open(), "pressing H opens the card and pauses")
	root.push_input(_key(KEY_ESCAPE))
	_check(not card.is_open() and not paused and not pause.is_open(), "Esc closes the card, no pause screen")
	root.push_input(_key(KEY_ESCAPE))
	_check(pause.is_open() and paused, "Esc then opens the pause screen")
	root.push_input(h)
	_check(not card.is_open() and pause.is_open(), "H does nothing under the pause screen")
	pause.close()
	_check(not paused, "closing the pause screen carries on")


func _check_map() -> void:
	var map := _main.get_node("FlightMap") as FlightMap
	var inside := Rect2(Vector2.ZERO, Vector2.ONE * CourseMap.SIZE)
	_check(map.shown, "map shows at the start")
	_check(map.runway.size() == 2 and inside.has_point(map.runway[0]) and inside.has_point(map.runway[1]),
		"runway is on the map")
	_check(map.runway[0].y > map.runway[1].y and absf(map.runway[0].x - map.runway[1].x) < 1.0,
		"test runway runs north, up the map")
	var path := _main.get_node("SkyPath") as SkyPath
	var all_in := true
	for i in SkyPath.POINTS.size():
		all_in = all_in and inside.has_point(map.to_map(path.point(i)))
	_check(all_in, "every ring is on the map")
	var plane := _main.get_node("Plane") as Node3D
	_check(map.to_map(plane.global_position).distance_to(map.runway[0]) < 10.0, "plane starts at the runway's south end")
	var far := map.arrow_spot(Vector3(50000, 0, -50000))
	_check(inside.has_point(far), "a plane far away still shows at the map's edge")
	map.toggle()
	_check(not map.shown, "N turns the map off")
	map.toggle()


func _check_readout() -> void:
	var hud := _main.get_node("FlightHud") as FlightHud
	_check(hud.readout_shown(), "numbers show at the start")
	hud.toggle_readout()
	_check(not hud.readout_shown(), "F3 hides the numbers")
	hud.toggle_readout()
	_check(hud.readout_shown(), "F3 shows them again")


func _check_rings() -> void:
	var path := _main.get_node("SkyPath") as SkyPath
	var was := path.active
	root.push_input(_key(KEY_L))
	_check(path.active != was and path.visible == path.active, "L turns the rings off")
	var up := InputEventJoypadButton.new()
	up.button_index = JOY_BUTTON_DPAD_UP
	up.pressed = true
	root.push_input(up)
	_check(path.active == was, "D-pad up turns them back on")
	root.push_input(_key(KEY_G))
	_check(path.active == was, "G does nothing here")


func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	return key


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
