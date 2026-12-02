class_name StartMenu
extends Control
## First screen: pick Drive or Fly. Drive opens the track menu; Fly shows a second page to
## pick where to fly: Clarion or the test field. Escape or B on that page comes back.
## Works with the mouse, the keyboard (arrows and Enter) or a gamepad (stick and A).

const SCENE := "res://menu/start_menu.tscn"
const FLIGHT_SCENE := "res://flight/flight_main.tscn"
const CHOICES := [
	{"name": "Drive", "about": "Race a car on a practice track, Watkins Glen or the roads round Clarion.",
			"scene": "res://menu/track_menu.tscn"},
	{"name": "Fly", "about": "Take a small trainer plane off a runway and fly it.", "page": "fly"},
]
const FLY_CHOICES := [
	{"name": "Clarion", "about": "Take off from Clarion County Airport and fly over the hills and the town.",
			"world": FlightMain.CLARION},
	{"name": "Test field", "about": "A long runway on flat open ground. Nothing to hit.",
			"world": FlightMain.TEST_FIELD},
]
const MAIN_HINT := "Click one, or use arrows and Enter, or the stick and A."
const FLY_HINT := "Where to fly? Escape or B goes back."

## "main" or "fly".
var page := "main"

@onready var _buttons: VBoxContainer = %Buttons
@onready var _loading: Label = %Loading
@onready var _hint: Label = %Hint


func _ready() -> void:
	_show_page("main")


func _show_page(name_: String) -> void:
	page = name_
	for old in _buttons.get_children():
		_buttons.remove_child(old)
		old.queue_free()
	var entries := FLY_CHOICES if page == "fly" else CHOICES
	for entry in entries:
		var button := Button.new()
		button.text = "%s\n%s" % [entry.name, entry.about]
		button.custom_minimum_size = Vector2(760, 120)
		button.add_theme_font_size_override("font_size", 30)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_stylebox_override("focus", TrackMenu.focus_box())
		button.pressed.connect(_pick.bind(entry))
		_buttons.add_child(button)
	_hint.text = FLY_HINT if page == "fly" else MAIN_HINT
	(_buttons.get_child(0) as Button).grab_focus.call_deferred()


func _pick(entry: Dictionary) -> void:
	if entry.has("page"):
		_show_page(entry.page)
	elif entry.has("world"):
		FlightMain.world_path = entry.world
		FlightMain.show_controls = true
		_open(FLIGHT_SCENE)
	else:
		_open(entry.scene)


func _unhandled_input(event: InputEvent) -> void:
	if page != "fly" or _loading.visible:
		return
	var back := event.is_action_pressed("ui_cancel")
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		back = true
	if back:
		get_viewport().set_input_as_handled()
		_show_page("main")
		# Land on Fly again, where the player came from.
		(_buttons.get_child(1) as Button).grab_focus.call_deferred()


func _open(scene_path: String) -> void:
	for button in _buttons.get_children():
		button.disabled = true
	_loading.show()
	await get_tree().process_frame
	await get_tree().process_frame
	var next: Node = load(scene_path).instantiate()
	get_tree().root.add_child(next)
	get_tree().current_scene = next
	queue_free()


## Leaves whatever game is running and shows this screen again. Used by the pause screens.
static func open_from(tree: SceneTree) -> void:
	tree.paused = false
	var old := tree.current_scene
	var start: Node = (load(SCENE) as PackedScene).instantiate()
	tree.root.add_child(start)
	tree.current_scene = start
	if old != null:
		old.queue_free()
