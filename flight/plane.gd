class_name Aircraft
extends RigidBody3D
## Semi-realistic small plane. Knows nothing about the world or who flies it.
## A pilot sets elevator, aileron, rudder, throttle and brake.
##
## Axes, as everywhere in Godot: -Z is the nose, +Y is up, +X is the right wing.

const AIR_DENSITY := 1.225
## Below this air speed in m/s the air does nothing worth working out.
const MIN_AIR_SPEED := 1.0
## Friction stiffness of a tire, in N per m/s of sliding. Capped by the tire's grip.
const TIRE_STIFFNESS := 8000.0
const ROLL_STIFFNESS := 4000.0

@export var setup: PlaneSetup

## Pilot inputs. Elevator: -1 nose down to 1 nose up. Aileron: -1 roll left to 1 roll right.
## Rudder: -1 yaw left to 1 yaw right; on the ground it also steers the nose wheel.
var elevator := 0.0
var aileron := 0.0
var rudder := 0.0
## Throttle lever, 0 to 1. The engine follows it a little behind (see engine_level).
var throttle := 0.0
## Wheel brakes, 0 to 1.
var brake := 0.0

## What the engine gives now, 0 to 1.
var engine_level := 0.0
## True after a crash: the engine is stopped and ignores the throttle until the plane is placed.
var engine_out := false
## Angle between the nose and the path through the air, in radians. Positive nose above path.
var angle_of_attack := 0.0
## Sideways angle of the airflow, in radians. Positive when the air comes from the right.
var sideslip := 0.0
## True for each wheel touching the ground: nose, left main, right main.
var wheels_down: Array[bool] = [false, false, false]
## Weight on each wheel now, in N.
var wheel_loads: Array[float] = [0.0, 0.0, 0.0]
## Sideways push felt in the seat, in g, smoothed. 0 when a turn is flown cleanly; it moves
## the ball on the turn gauge.
var lateral_g := 0.0

var _last_velocity := Vector3.ZERO

var _place_pending := false
var _place_target := Transform3D.IDENTITY

## Sent after place_at() has moved the plane.
signal placed


func _ready() -> void:
	if setup == null:
		setup = PlaneSetup.new()
	mass = setup.mass
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	# Body axes: X pitches, Y yaws, Z rolls.
	inertia = Vector3(setup.inertia_pitch, setup.inertia_yaw, setup.inertia_roll)


## Speed through the air in m/s. There is no wind yet, so this is the ground speed too.
func air_speed() -> float:
	return linear_velocity.length()


## Height of the centre of mass above the world's zero, in m.
func altitude() -> float:
	return global_position.y


## Nose angle above the horizon, in radians.
func pitch_angle() -> float:
	return asin(clampf(-global_basis.z.normalized().y, -1.0, 1.0))


## Bank angle, in radians. Positive with the right wing down.
func bank_angle() -> float:
	return asin(clampf(-global_basis.x.normalized().y, -1.0, 1.0))


## Compass heading of the nose in degrees, 0 to 360. -Z is north, +X is east.
func heading() -> float:
	var f := -global_basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func on_ground() -> bool:
	return wheels_down.has(true)


## True when the wing is past its stall angle.
func is_stalled() -> bool:
	return absf(angle_of_attack) > deg_to_rad(setup.stall_angle_deg) and air_speed() > 5.0


## Moves the plane to a place, stopped, engine at idle. Takes effect on the next physics step.
func place_at(where: Transform3D) -> void:
	_place_target = where
	_place_pending = true


func is_placing() -> bool:
	return _place_pending


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not _place_pending:
		return
	_place_pending = false
	state.transform = _place_target
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	lateral_g = 0.0
	throttle = 0.0
	engine_level = 0.0
	engine_out = false
	reset_physics_interpolation()
	placed.emit.call_deferred()


func _physics_process(delta: float) -> void:
	if engine_out:
		engine_level = 0.0
	else:
		engine_level = move_toward(engine_level, clampf(throttle, 0.0, 1.0), setup.throttle_rate * delta)
	_apply_air()
	_apply_engine()
	_apply_gear(0, setup.nose_wheel, true, false)
	_apply_gear(1, setup.main_wheel_left, false, true)
	_apply_gear(2, setup.main_wheel_right, false, true)
	# Push felt in the seat: the change in velocity, plus the ground holding us up against
	# gravity. Way of working it out from Flight Sim Starter's aircraft.gd.
	var felt := (linear_velocity - _last_velocity) / delta + Vector3(0, 9.81, 0)
	_last_velocity = linear_velocity
	lateral_g = lerpf(lateral_g, felt.dot(global_basis.x) / 9.81, 0.1)


## Lift coefficient for an angle of attack. Straight line up to the stall, then it falls
## away toward what a flat plate gives.
func lift_coefficient(alpha: float) -> float:
	var stall := deg_to_rad(setup.stall_angle_deg)
	var plate := 1.2 * sin(2.0 * alpha)
	var edge := stall if alpha > 0.0 else -stall
	if absf(alpha) <= stall:
		return setup.lift_at_zero + setup.lift_slope * alpha
	var peak := setup.lift_at_zero + setup.lift_slope * edge
	var past := clampf((absf(alpha) - stall) / deg_to_rad(8.0), 0.0, 1.0)
	return lerpf(peak, plate, past)


## Drag coefficient: base drag, drag caused by lift, and a big rise past the stall.
func drag_coefficient(alpha: float, lift: float) -> float:
	var induced := lift * lift / (PI * setup.span_efficiency * setup.aspect_ratio())
	var stall := deg_to_rad(setup.stall_angle_deg)
	var past := clampf((absf(alpha) - stall) / deg_to_rad(8.0), 0.0, 1.0)
	var plate := 1.8 * sin(alpha) * sin(alpha)
	return setup.drag_base + lerpf(induced, maxf(induced, plate), past)


func _apply_air() -> void:
	var b := global_basis.orthonormalized()
	var to_body := b.transposed()
	var v := linear_velocity
	var v_body := to_body * v
	var speed := v.length()
	if speed < MIN_AIR_SPEED:
		angle_of_attack = 0.0
		sideslip = 0.0
		return
	angle_of_attack = atan2(-v_body.y, -v_body.z)
	sideslip = asin(clampf(v_body.x / speed, -1.0, 1.0))
	var alpha := angle_of_attack
	var beta := sideslip
	var q_bar := 0.5 * AIR_DENSITY * speed * speed
	var s := setup.wing_area

	# Forces: lift across the path, drag against it, side force from a slip.
	var cl := lift_coefficient(alpha)
	var cd := drag_coefficient(alpha, cl)
	var along := v / speed
	var lift_dir := b.x.cross(along)
	if lift_dir.length_squared() > 1e-6:
		lift_dir = lift_dir.normalized()
	var force := q_bar * s * (cl * lift_dir - cd * along)
	force += q_bar * s * setup.side_from_slip * beta * b.x
	apply_central_force(force)

	# Turning moments. Rates are made dimensionless the usual way, by span or chord over 2V.
	var w := to_body * angular_velocity
	var pitch_rate := w.x  # + nose up
	var roll_rate := -w.z  # + right wing down
	var yaw_rate := -w.y  # + nose right
	var half_b := setup.wing_span / (2.0 * speed)
	var half_c := setup.wing_chord / (2.0 * speed)
	var de := clampf(elevator, -1.0, 1.0) * deg_to_rad(setup.elevator_max_deg)
	var da := clampf(aileron, -1.0, 1.0) * deg_to_rad(setup.aileron_max_deg)
	var dr := clampf(rudder, -1.0, 1.0) * deg_to_rad(setup.rudder_max_deg)
	# sin() keeps the pointing-back moment sensible when the plane is far off its path.
	var cm := setup.pitch_zero + setup.pitch_stability * sin(alpha) \
			+ setup.pitch_damping * pitch_rate * half_c + setup.elevator_power * de
	var c_roll := setup.roll_from_slip * beta + setup.roll_damping * roll_rate * half_b \
			+ setup.roll_from_yaw * yaw_rate * half_b + setup.aileron_power * da
	var cn := setup.yaw_stability * beta + setup.yaw_damping * yaw_rate * half_b \
			+ setup.rudder_power * dr
	var pitch_moment := q_bar * s * setup.wing_chord * cm
	var roll_moment := q_bar * s * setup.wing_span * c_roll
	var yaw_moment := q_bar * s * setup.wing_span * cn
	apply_torque(b * Vector3(pitch_moment, -yaw_moment, -roll_moment))


## Propeller thrust: a fixed most at a standstill, then falling as speed rises, because the
## engine's power is fixed.
func thrust() -> float:
	var forward := maxf(linear_velocity.dot(-global_basis.z), 1.0)
	var by_power := setup.propeller_efficiency * setup.engine_power / forward
	return engine_level * minf(setup.static_thrust, by_power)


func _apply_engine() -> void:
	apply_central_force(-global_basis.z.normalized() * thrust())


## One wheel: a spring on a ray straight down the strut, rolling and brake drag along the
## wheel, and tire grip across it.
func _apply_gear(index: int, mount_local: Vector3, steers: bool, brakes: bool) -> void:
	var b := global_basis.orthonormalized()
	var up := b.y
	var mount := global_transform * mount_local
	var query := PhysicsRayQueryParameters3D.create(mount, mount - up * setup.gear_length)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		wheels_down[index] = false
		wheel_loads[index] = 0.0
		return
	var contact: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var offset := contact - global_position
	var point_velocity := linear_velocity + angular_velocity.cross(offset)
	var compression := setup.gear_length - mount.distance_to(contact)
	var load := maxf(0.0, setup.gear_spring * compression - setup.gear_damping * point_velocity.dot(up))
	wheels_down[index] = true
	wheel_loads[index] = load

	var forward := -b.z
	if steers:
		forward = forward.rotated(up, -clampf(rudder, -1.0, 1.0) * deg_to_rad(setup.nose_steer_deg))
	forward = (forward - normal * forward.dot(normal)).normalized()
	var side := forward.cross(normal).normalized()
	var roll_cap := setup.rolling_resistance * load
	if brakes:
		roll_cap += setup.brake_grip * clampf(brake, 0.0, 1.0) * load
	var along := -clampf(point_velocity.dot(forward) * ROLL_STIFFNESS, -roll_cap, roll_cap)
	var grip := setup.tire_grip * load
	var across := -clampf(point_velocity.dot(side) * TIRE_STIFFNESS, -grip, grip)
	apply_force(up * load + forward * along + side * across, offset)
