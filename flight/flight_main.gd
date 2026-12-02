class_name FlightMain
extends Node3D
## The flying game: a world to fly over, the plane, its pilot, the chase camera and the
## readout. The world is Clarion or the test field, picked on the start menu.
## Y or R puts the plane back at the start of the runway, and so does a crash after a few
## seconds (see CrashWatch). L or D-pad up turns the sky-path rings on and off.
## Run on its own with
## godot --path . res://flight/flight_main.tscn

const CLARION := "res://flight/clarion_world.tscn"
const TEST_FIELD := "res://flight/field.tscn"
## The test field's runway length, in m.
const TEST_RUNWAY := 1000.0
## Below this height the plane has fallen through a world with no fall_limit(); put it back.
const FALL_LIMIT := -20.0

## The world the next flying game loads. Set by the start menu before it opens this scene.
static var world_path := TEST_FIELD
## Show the controls card when the flight starts. Set by the start menu.
static var show_controls := false

var world: Node3D

@onready var _plane: Aircraft = $Plane
@onready var _crash_watch: CrashWatch = $CrashWatch
var _spawn: Marker3D
var _fall_limit := FALL_LIMIT


func _ready() -> void:
	world = (load(world_path) as PackedScene).instantiate()
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	_spawn = world.get_node("Spawn")
	if world.has_method("fall_limit"):
		_fall_limit = world.fall_limit()
	var frame: Node3D = world.get_node_or_null("PathFrame")
	var runway := frame.global_transform if frame != null else Transform3D.IDENTITY
	($SkyPath as SkyPath).set_frame(runway)
	($FlightMap as FlightMap).set_runway(runway,
		world.runway_length() if world.has_method("runway_length") else TEST_RUNWAY)
	_plane.global_transform = _spawn.global_transform


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset_car") or _plane.global_position.y < _fall_limit \
			or _crash_watch.reset_due():
		reset()


func _unhandled_input(event: InputEvent) -> void:
	# L, like the racer's road guide; D-pad up too, which is free here.
	if event.is_action_pressed("toggle_guide") or (event is InputEventJoypadButton
			and event.is_action_pressed("toggle_ghost")):
		toggle_rings()


## Turns the sky-path rings on or off. A new help level sets them again.
func toggle_rings() -> void:
	var path := $SkyPath as SkyPath
	path.active = not path.active


## Puts the plane back at the start of the runway, clearing any crash first.
func reset() -> void:
	_crash_watch.clear()
	_plane.place_at(_spawn.global_transform)
