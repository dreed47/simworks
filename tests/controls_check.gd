extends SceneTree
## Headless check for the controls card: it stays closed when a test loads the game, X and H
## open it, B and Enter close it, A does not, and it shares the pause with the tuning panel.
## Touches no files.
## Run: godot --headless --path . -s tests/controls_check.gd

var _failed := false
var _ticks := 0
var _main: Node


func _initialize() -> void:
	Main.show_controls = false
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_ticks += 1
	if _ticks < 3:
		return false
	_check_starts_closed()
	_check_keys()
	_check_pause()
	_main.free()
	print("CONTROLS CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _card():
	return _main.get_node("ControlsCard")


func _check_starts_closed() -> void:
	_check(not _card().is_open() and not paused, "loading the game directly leaves the card closed")


func _check_keys() -> void:
	var card = _card()
	var h := InputEventKey.new()
	h.physical_keycode = KEY_H
	h.pressed = true
	_check(card.wants_open(h), "H opens the card")
	var x := InputEventJoypadButton.new()
	x.button_index = JOY_BUTTON_X
	x.pressed = true
	_check(x.is_action_pressed("show_controls") and card.wants_open(x), "X button opens the card")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	_check(card.wants_open(esc) and card.wants_close(esc), "Esc opens and closes the card")
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	_check(not card.wants_close(a), "A does not close the card")
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	_check(card.wants_close(b), "B closes the card")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	_check(enter.is_action_pressed("ui_accept") and card.wants_close(enter), "Enter closes the card")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	_check(space.is_action_pressed("handbrake") and not card.wants_close(space), "Space does not close the card")


func _check_pause() -> void:
	var card = _card()
	var tuning: CanvasLayer = _main.get_node("TuningPanel")
	card.open()
	_check(card.is_open() and paused, "opening the card pauses the game")
	tuning.toggle()
	_check(tuning.is_open() and paused, "tuning can open while the card is up")
	card.close()
	_check(not card.is_open() and tuning.is_open() and paused, "closing the card leaves the tuning panel paused")
	tuning.close()
	_check(not tuning.is_open() and not paused, "closing the tuning panel drives again")
	card.open()
	card.close()
	_check(not card.is_open() and not paused, "closing the card on its own drives again")


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
