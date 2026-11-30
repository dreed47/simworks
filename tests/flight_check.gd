extends SceneTree
## Headless check of the plane's flight model on the test field. A simple autopilot flies
## it through each test in turn and the numbers are compared with a real small trainer:
## sitting on its wheels, taxiing and braking, takeoff speed and run, climb rate, top
## speed, stall speed, stall recovery and roll rate. Touches no files.
## Run: godot --headless --path . -s tests/flight_check.gd

const HZ := 120
const KT := 1.94384

var _failed := false
var _field: Node3D
var _plane: Aircraft
var _spawn: Transform3D
var _phase := ""
var _t := 0
var _pitch_target := 0.0
var _mark := {}


func _initialize() -> void:
	_field = load("res://flight/field.tscn").instantiate()
	root.add_child(_field)
	_spawn = _field.get_node("Spawn").transform
	_plane = load("res://flight/plane.tscn").instantiate()
	_plane.transform = _spawn
	root.add_child(_plane)
	_go("settle")


func _go(phase: String) -> void:
	_phase = phase
	_t = 0
	_mark = {}


func _physics_process(_delta: float) -> bool:
	_t += 1
	var p: Aircraft = _plane
	if OS.get_environment("FLIGHT_TRACE") != "" and _t % HZ == 0:
		print("    %s %3ds V %.1f alt %.1f vy %.2f pitch %.1f aoa %.1f elev %.2f thrust %.0f wheels %s" % [_phase, _t / HZ,
				p.air_speed(), p.altitude(), p.linear_velocity.y, rad_to_deg(p.pitch_angle()),
				rad_to_deg(p.angle_of_attack), p.elevator, p.thrust(), p.wheels_down])
	match _phase:
		"settle":
			if _t == 2 * HZ:
				_check(p.wheels_down == [true, true, true], "all three wheels on the ground")
				_check(p.linear_velocity.length() < 0.2, "sits still (%.2f m/s)" % p.linear_velocity.length())
				_check(absf(rad_to_deg(p.pitch_angle())) < 3.0, "sits about level (%.1f°)" % rad_to_deg(p.pitch_angle()))
				_go("taxi")
				_mark.heading = p.heading()
		"taxi":
			p.throttle = 0.35
			p.rudder = 0.7
			if _t == 10 * HZ:
				var turned := absf(angle_difference(deg_to_rad(_mark.heading), deg_to_rad(p.heading())))
				_check(rad_to_deg(turned) > 30.0, "nose wheel turns it right on the ground (%.0f°)" % rad_to_deg(turned))
				_check(p.linear_velocity.length() > 2.0, "taxis (%.1f m/s)" % p.linear_velocity.length())
				_go("brake")
		"brake":
			p.throttle = 0.0
			p.rudder = 0.0
			p.brake = 1.0
			if _t == 6 * HZ:
				_check(p.linear_velocity.length() < 0.3, "brakes stop it (%.2f m/s)" % p.linear_velocity.length())
				p.brake = 0.0
				p.place_at(_spawn)
				_go("lineup")
		"lineup":
			if _t == HZ:
				_check(p.global_position.distance_to(_spawn.origin) < 0.3, "place_at puts it back on the runway")
				_go("takeoff")
				_mark.start = p.global_position
		"takeoff":
			p.throttle = 1.0
			_level_wings()
			var v := p.air_speed()
			if v < 27.0:
				p.elevator = 0.0
			else:
				_pitch_target = deg_to_rad(8.0)
				_hold_pitch()
			if not _mark.has("lift") and not p.on_ground():
				_mark.lift = true
				var run: float = Vector2(p.global_position.x - _mark.start.x, p.global_position.z - _mark.start.z).length()
				_check(run > 150.0 and run < 450.0, "takeoff run %.0f m (150-450)" % run)
				_check(v > 25.0 and v < 33.0, "lifts off at %.1f m/s, %.0f kt (25-33 m/s)" % [v, v * KT])
			if p.altitude() > 30.0:
				_check(_mark.has("lift"), "left the ground")
				_pitch_target = p.pitch_angle()
				_go("climb")
			elif _t > 60 * HZ:
				_check(false, "climbs to 30 m within 60 s (at %.0f m)" % p.altitude())
				return _finish()
		"climb":
			p.throttle = 1.0
			_level_wings()
			# Trade nose angle for speed to hold the best climb speed.
			_pitch_target = clampf(_pitch_target + 0.00012 * (p.air_speed() - 38.0), deg_to_rad(-5.0), deg_to_rad(15.0))
			_hold_pitch()
			if _t == 20 * HZ:
				_mark.alt = p.altitude()
			if _t == 40 * HZ:
				var rate: float = (p.altitude() - _mark.alt) / 20.0
				_check(rate > 2.5 and rate < 5.0, "climbs %.1f m/s, %.0f ft/min, at %.0f m/s (2.5-5)" % [rate, rate * 196.85, p.air_speed()])
				_go("cruise")
				_mark.target = p.altitude()
		"cruise":
			p.throttle = 1.0
			_level_wings()
			_hold_altitude(_mark.target)
			if _t == 90 * HZ:
				var v := p.air_speed()
				_check(v > 55.0 and v < 66.0, "top speed level %.1f m/s, %.0f kt (55-66)" % [v, v * KT])
				_check(absf(p.altitude() - _mark.target) < 15.0, "holds height in cruise")
				_go("roll")
		"roll":
			p.throttle = 1.0
			_hold_altitude(p.altitude())
			if _t <= HZ:
				p.aileron = 1.0
			if _t == HZ:
				var bank := rad_to_deg(p.bank_angle())
				_check(bank > 30.0 and bank < 75.0, "full right aileron for 1 s banks %.0f° right (30-75)" % bank)
				p.aileron = 0.0
			if _t > HZ:
				_level_wings()
			if _t == 8 * HZ:
				_check(absf(rad_to_deg(p.bank_angle())) < 5.0, "levels its wings again")
				_go("stall")
				_mark.target = p.altitude()
		"stall":
			p.throttle = 0.0
			_level_wings()
			_hold_altitude(_mark.target)
			if not _mark.has("stalled") and p.angle_of_attack > deg_to_rad(p.setup.stall_angle_deg):
				_mark.stalled = true
				var v := p.air_speed()
				_check(v > 22.0 and v < 28.0, "stalls at %.1f m/s, %.0f kt (22-28)" % [v, v * KT])
				_go("recover")
				_mark.alt = p.altitude()
			elif _t > 60 * HZ:
				_check(false, "reaches the stall within 60 s (%.1f m/s)" % p.air_speed())
				return _finish()
		"recover":
			# Nose down and full power, then level off.
			p.throttle = 1.0
			_level_wings()
			_pitch_target = deg_to_rad(-5.0) if _t < 2 * HZ else deg_to_rad(3.0)
			_hold_pitch()
			if _t == 10 * HZ:
				var lost: float = _mark.alt - p.altitude()
				_check(not p.is_stalled(), "flying again after the stall")
				_check(p.air_speed() > 30.0, "speed back up (%.1f m/s)" % p.air_speed())
				_check(lost < 120.0, "lost %.0f m recovering (under 120)" % lost)
				return _finish()
	return false


func _finish() -> bool:
	print("FLIGHT CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


## Elevator from the difference between wanted and actual nose angle, damped by pitch rate.
func _hold_pitch() -> void:
	var q := (_plane.global_basis.transposed() * _plane.angular_velocity).x
	_plane.elevator = clampf(6.0 * (_pitch_target - _plane.pitch_angle()) - 1.5 * q, -1.0, 1.0)


func _hold_altitude(target: float) -> void:
	var climb := _plane.linear_velocity.y
	_pitch_target = clampf(0.01 * (target - _plane.altitude()) - 0.03 * climb,
			deg_to_rad(-10.0), deg_to_rad(25.0))
	# Level flight needs the nose above the path by the angle of attack.
	_pitch_target += _plane.angle_of_attack
	_pitch_target = clampf(_pitch_target, deg_to_rad(-10.0), deg_to_rad(30.0))
	_hold_pitch()


func _level_wings() -> void:
	var roll_rate := -(_plane.global_basis.transposed() * _plane.angular_velocity).z
	_plane.aileron = clampf(-2.0 * _plane.bank_angle() - 0.5 * roll_rate, -1.0, 1.0)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
