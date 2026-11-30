class_name FlightMain
extends Node3D
## The flying game: the test field, the plane, its pilot, the chase camera and the readout.
## Y or R puts the plane back at the start of the runway. Run on its own with
## godot --path . res://flight/flight_main.tscn

## Below this height the plane has fallen through the world; put it back.
const FALL_LIMIT := -20.0

@onready var _plane: Aircraft = $Plane
@onready var _spawn: Marker3D = $Field/Spawn


func _ready() -> void:
	_plane.global_transform = _spawn.global_transform


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset_car") or _plane.global_position.y < FALL_LIMIT:
		_plane.place_at(_spawn.global_transform)
