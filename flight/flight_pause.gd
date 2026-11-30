class_name FlightPause
extends CanvasLayer
## Pause screen for the flying game. Esc or the Menu (Start) button pauses and shows it.
## B, Enter, Esc, Menu or a click carries on flying. Y or Backspace goes back to the
## Drive or Fly screen. Up and down change the help level.

const INK := Color(0.95, 0.95, 0.96)

## Optional. Its level shows here, and up and down change it.
@export var aids: FlightAids

var _text: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var text := Label.new()
	_text = text
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.add_theme_font_size_override("font_size", 48)
	text.add_theme_color_override("font_color", INK)
	add_child(text)
	_refresh()
	visible = false


func _refresh() -> void:
	var help := ""
	if aids != null:
		help = "Help level:  %s\n%s\nUp or down: change\n\n" % [aids.level_name(), aids.settings().about]
	_text.text = "Paused\n\n" + help + "B or Enter: keep flying\nY or Backspace: main menu"


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_tree().paused = true


func close() -> void:
	visible = false
	get_tree().paused = false


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if not is_open():
		if event.is_action_pressed("pause"):
			open()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("main_menu"):
		StartMenu.open_from(get_tree())
	elif aids != null and (event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")):
		aids.set_level(aids.level + (-1 if event.is_action_pressed("ui_up") else 1))
		_refresh()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("ui_accept") \
			or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B) \
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		close()
