class_name FlightMain
extends Node3D
## The flying game: a world to fly over, the plane, its pilot, the chase camera and the
## readout. The world is Clarion or the test field, picked on the start menu.
## Y or R puts the plane back at the start of the runway, and so does a crash after a few
## seconds (see CrashWatch). Run on its own with
## godot --path . res://flight/flight_main.tscn

const CLARION := "res://flight/clarion_world.tscn"
const TEST_FIELD := "res://flight/field.tscn"
## Below this height the plane has fallen through a world with no fall_limit(); put it back.
const FALL_LIMIT := -20.0

## The world the next flying game loads. Set by the start menu before it opens this scene.
static var world_path := TEST_FIELD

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
	($SkyPath as SkyPath).set_frame(frame.global_transform if frame != null else Transform3D.IDENTITY)
	_plane.global_transform = _spawn.global_transform


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset_car") or _plane.global_position.y < _fall_limit \
			or _crash_watch.reset_due():
		reset()


## Puts the plane back at the start of the runway, clearing any crash first.
func reset() -> void:
	_crash_watch.clear()
	_plane.place_at(_spawn.global_transform)
