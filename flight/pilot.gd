class_name Pilot
extends Node
## Reads the gamepad or keyboard and flies the plane. Stick and pedal inputs move smoothly,
## so a key press does not slam a control surface. The throttle works like a real lever:
## hold RT or W to push it in, LT or S to pull it out, and it stays where you leave it.
## The help level (FlightAids) can change the stick before it reaches the plane, and the
## Autopilot flies the stick while it is on.

## How fast stick and rudder inputs follow the controls, in full travels per second.
const CONTROL_RATE := 3.0
## How fast the throttle lever moves while a button is held, in full travels per second.
const THROTTLE_RATE := 0.5

@export var plane: Aircraft
## Optional beginner help.
@export var aids: FlightAids
## Optional. While it is on it flies the stick; holding the stick well over takes over.
@export var autopilot: Autopilot

## Smoothed stick, before the aids.
var stick := Vector2.ZERO


func _physics_process(delta: float) -> void:
	if plane == null:
		return
	var pitch := Input.get_axis("fly_pitch_down", "fly_pitch_up")
	var roll := Input.get_axis("fly_roll_left", "fly_roll_right")
	var yaw := Input.get_axis("fly_yaw_left", "fly_yaw_right")
	# On the ground the stick also steers the nose wheel, as rudder pedals do in a real plane,
	# so a beginner can taxi with one stick.
	if plane.on_ground() and absf(yaw) < 0.05:
		yaw = roll
	var step := CONTROL_RATE * delta
	stick.x = move_toward(stick.x, pitch, step)
	stick.y = move_toward(stick.y, roll, step)
	var fly := stick if aids == null else aids.adjust(stick.x, stick.y)
	if autopilot != null and autopilot.on:
		# Hand it the raw stick so a hard move takes over at once.
		var mine := autopilot.fly(pitch, roll, delta)
		if autopilot.on:
			fly = mine
	plane.elevator = fly.x
	plane.aileron = fly.y
	plane.rudder = move_toward(plane.rudder, yaw, step)
	var lever := Input.get_action_strength("fly_throttle_up") - Input.get_action_strength("fly_throttle_down")
	plane.throttle = clampf(plane.throttle + lever * THROTTLE_RATE * delta, 0.0, 1.0)
	plane.brake = Input.get_action_strength("fly_brake")
