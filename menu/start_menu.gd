class_name StartMenu
extends Control
## First screen: pick Drive or Fly. Drive opens the track menu; Fly starts the plane on its
## test field. Works with the mouse, the keyboard (arrows and Enter) or a gamepad (stick and A).

const SCENE := "res://menu/start_menu.tscn"
const CHOICES := [
	{"name": "Drive", "about": "Race a car on a practice track, Watkins Glen or the roads round Clarion.",
			"scene": "res://menu/track_menu.tscn"},
	{"name": "Fly", "about": "Take a small trainer plane off a runway and fly it.",
			"scene": "res://flight/flight_main.tscn"},
]

@onready var _buttons: VBoxContainer = %Buttons
@onready var _loading: Label = %Loading


func _ready() -> void:
	for entry in CHOICES:
		var button := Button.new()
		button.text = "%s\n%s" % [entry.name, entry.about]
		button.custom_minimum_size = Vector2(760, 120)
		button.add_theme_font_size_override("font_size", 30)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_stylebox_override("focus", TrackMenu.focus_box())
		button.pressed.connect(_open.bind(entry.scene))
		_buttons.add_child(button)
	(_buttons.get_child(0) as Button).grab_focus.call_deferred()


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
