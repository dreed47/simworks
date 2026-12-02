extends SceneTree
## Headless check for the Drive or Fly screen: two buttons, the first has focus, Drive opens
## the track menu, Escape there comes back, Fly shows Clarion or Test field (Escape comes
## back), Test field starts the plane, and both games' pause
## screens go back to this screen with Backspace. Writes no files.
## Run: godot --headless --path . -s tests/start_menu_check.gd

var _failed := false
var _frames := 0
var _step := "start"


func _initialize() -> void:
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	_check(a.is_action_pressed("ui_accept"), "gamepad A picks a menu button")
	_check(ProjectSettings.get_setting("application/run/main_scene") == "res://menu/start_menu.tscn",
			"the game opens on the Drive or Fly screen")
	_open_start()


func _open_start() -> void:
	var menu: Node = load("res://menu/start_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	match _step:
		"start":
			var buttons: Array[Node] = current_scene.get_node("%Buttons").get_children()
			_check(buttons.size() == 2, "two buttons (%d)" % buttons.size())
			if buttons.size() != 2:
				return _finish()
			_check(buttons[0].has_focus(), "first button has focus, so Enter or A works at once")
			_check(buttons[0].text.begins_with("Drive") and buttons[1].text.begins_with("Fly"), "Drive then Fly")
			buttons[0].pressed.emit()
			_next("drive")
		"drive":
			if _frames < 8:
				return false
			_check(current_scene is TrackMenu, "Drive opens the track menu")
			_key(KEY_ESCAPE)
			_next("back")
		"back":
			_check(current_scene is StartMenu, "Escape on the track menu goes back")
			current_scene.get_node("%Buttons").get_child(1).pressed.emit()
			_next("fly_page")
		"fly_page":
			var buttons: Array[Node] = current_scene.get_node("%Buttons").get_children()
			_check(buttons.size() == 2 and buttons[0].text.begins_with("Clarion")
					and buttons[1].text.begins_with("Test field"), "Fly shows Clarion then Test field")
			_check(buttons[0].has_focus(), "Clarion has focus")
			_key(KEY_ESCAPE)
			_next("fly_page_back")
		"fly_page_back":
			var buttons: Array[Node] = current_scene.get_node("%Buttons").get_children()
			_check(current_scene is StartMenu and buttons[0].text.begins_with("Drive"),
					"Escape on the Fly page goes back to Drive or Fly")
			_check(buttons[1].has_focus(), "back on Fly, where you came from")
			buttons[1].pressed.emit()
			_next("fly_pick")
		"fly_pick":
			current_scene.get_node("%Buttons").get_child(1).pressed.emit()
			_next("fly")
		"fly":
			if _frames < 8:
				return false
			_check(current_scene is FlightMain, "Test field starts the flying game")
			_check(FlightMain.world_path == FlightMain.TEST_FIELD, "on the test field")
			_check(root.get_children().filter(func(n): return n is StartMenu or n is TrackMenu).is_empty(),
					"no menu left behind")
			var card: FlightControlsCard = current_scene.get_node("FlightControlsCard")
			_check(card.is_open() and paused, "flying from the menu shows the controls card")
			_key(KEY_ENTER)
			_next("card_closed")
		"card_closed":
			var card: FlightControlsCard = current_scene.get_node("FlightControlsCard")
			_check(not card.is_open() and not paused, "Enter closes the card and flying starts")
			_key(KEY_ESCAPE)
			_next("fly_paused")
		"fly_paused":
			var pause: FlightPause = current_scene.get_node("FlightPause")
			_check(pause.is_open() and paused, "Esc pauses the flying game")
			_key(KEY_BACKSPACE)
			_next("from_fly")
		"from_fly":
			if _frames < 5:
				return false
			_check(current_scene is StartMenu and not paused, "Backspace on the pause screen goes to the main menu")
			_check(root.get_children().filter(func(n): return n is FlightMain).is_empty(), "flying game is gone")
			current_scene.get_node("%Buttons").get_child(0).pressed.emit()
			_next("to_track_menu")
		"to_track_menu":
			if _frames < 8:
				return false
			Main.show_controls = true
			current_scene.get_node("%Buttons").get_child(0).pressed.emit()
			_next("driving")
		"driving":
			if _frames < 30:
				return false
			_check(current_scene is Main and current_scene.get_node("ControlsCard").is_open() and paused,
					"driving starts with the controls card up")
			_key(KEY_BACKSPACE)
			_next("from_drive")
		"from_drive":
			if _frames < 5:
				return false
			_check(current_scene is StartMenu and not paused, "Backspace on the controls card goes to the main menu")
			_check(root.get_children().filter(func(n): return n is Main).is_empty(), "driving game is gone")
			return _finish()
	return false


func _finish() -> bool:
	print("START MENU CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key)


func _next(step: String) -> void:
	_step = step
	_frames = 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
