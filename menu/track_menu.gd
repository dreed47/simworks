class_name TrackMenu
extends Control
## Pick a track, then the game starts on it. Escape or B goes back to the start menu.
## Works with the mouse, the keyboard (arrows and Enter) or a gamepad (stick and A).

const MAIN_SCENE := "res://main.tscn"
const TRACKS := [
	{"name": "Practice track", "about": "Short hill circuit. Good for learning.",
			"scene": "res://track/ridge/ridge.tscn"},
	{"name": "Watkins Glen", "about": "Short course in New York. Real hills, 3.9 km, seven corners. The Boot is left out.",
			"scene": "res://track/glen/glen.tscn"},
	{"name": "Clarion loop", "about": "Real roads round Clarion, PA: Route 68, I-80, Route 66 and Route 322. 17 km a lap.",
			"scene": "res://track/clarion/clarion.tscn"},
	{"name": "Clarion detour", "about": "Start just before Route 66 meets Route 322, where the detour to Ridgewood Rd turns off.",
			"scene": "res://track/clarion/clarion.tscn", "start": "DetourSpawn"},
]

@onready var _buttons: VBoxContainer = %Buttons
@onready var _loading: Label = %Loading


func _ready() -> void:
	for entry in TRACKS:
		var button := Button.new()
		button.text = "%s\n%s" % [entry.name, entry.about]
		button.custom_minimum_size = Vector2(760, 120)
		button.add_theme_font_size_override("font_size", 30)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_stylebox_override("focus", focus_box())
		button.pressed.connect(_start.bind(entry.scene, entry.get("start", "")))
		_buttons.add_child(button)
	(_buttons.get_child(0) as Button).grab_focus.call_deferred()


## This project's ui_cancel is the Escape key only, so the B button is checked on its own.
func _unhandled_input(event: InputEvent) -> void:
	var b_button: bool = event is InputEventJoypadButton and event.pressed \
			and event.button_index == JOY_BUTTON_B
	if (event.is_action_pressed("ui_cancel") or b_button) and not _loading.visible:
		get_viewport().set_input_as_handled()
		go_back()


## Back to the Drive or Fly screen.
func go_back() -> void:
	StartMenu.open_from(get_tree())


func _start(track_scene: String, start_marker: String) -> void:
	for button in _buttons.get_children():
		button.disabled = true
	_loading.show()
	# Let "Loading…" show before the big track build stops the screen for a moment.
	await get_tree().process_frame
	await get_tree().process_frame
	Main.track_scene = load(track_scene)
	Main.start_marker = start_marker
	Main.show_controls = true
	var main: Node = load(MAIN_SCENE).instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	queue_free()


## A thick yellow frame, so it is easy to see which button Enter or A will pick.
static func focus_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(1.0, 0.8, 0.2)
	box.set_border_width_all(5)
	box.set_corner_radius_all(4)
	return box
