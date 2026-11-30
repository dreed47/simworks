extends SceneTree
## Headless check of flying at Clarion: the ground and the town load, the plane starts at the
## end of the airport's runway and settles on its wheels, the hills and the far ground can be
## landed on (nothing to fall through), the sky path rings circle the airport above the
## ground, and with full power the plane rolls straight down the runway. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/clarion_flight_check.gd

const HZ := 120

var _failed := false
var _ticks := 0
var _main: FlightMain
var _plane: Aircraft
var _world: FlightTerrain
var _frame: Transform3D
var _worst_side := 0.0


func _initialize() -> void:
	FlightMain.world_path = FlightMain.CLARION
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks == 1:
		_plane = _main.get_node("Plane")
		_world = _main.world as FlightTerrain
		_check(_world != null, "Clarion world loads")
		if _world == null:
			return _finish()
		_frame = _world.get_node("PathFrame").global_transform
		_check(_world.data.has("runway") and _world.data.runway.name.contains("Clarion"), "runway data read")
		_check(_world.get_node("Town").get_child_count() > 5, "town map built inside it")
		_check(_world.fall_limit() < _world.runway_top() - 100.0, "fall limit is well below the runway")
	elif _ticks == 3 * HZ:
		_check(_plane.wheels_down == [true, true, true], "plane sits on the runway (%s)" % [_plane.wheels_down])
		var local := _frame.affine_inverse() * _plane.global_position
		_check(absf(local.x) < 2.0, "plane is on the centre line (%.1f m off)" % local.x)
		_check(absf(local.y - 1.25) < 0.4, "plane is on the runway top (%.2f m up)" % local.y)
		_check_ground()
		_check_rings()
		_plane.throttle = 1.0
	elif _ticks > 3 * HZ and _ticks < 18 * HZ:
		if _plane.on_ground():
			var local := _frame.affine_inverse() * _plane.global_position
			_worst_side = maxf(_worst_side, absf(local.x))
	elif _ticks == 18 * HZ:
		var local := _frame.affine_inverse() * _plane.global_position
		var start: Vector3 = _frame.affine_inverse() * _main.get_node("World/Spawn").global_position
		_check(start.z - local.z > 150.0, "full power rolls it down the runway (%.0f m)" % (start.z - local.z))
		_check(_worst_side < 10.0, "it stays on the runway while on its wheels (%.1f m off)" % _worst_side)
		_check(_plane.air_speed() > 25.0, "it reaches flying speed (%.0f m/s)" % _plane.air_speed())
		return _finish()
	return false


## Rays straight down at a few places: hills outside the town, the far flat ground past the
## edge. Each must hit something solid.
func _check_ground() -> void:
	var space := _plane.get_world_3d().direct_space_state
	var places := {"hills west": Vector3(-10000, 0, 0), "hills south": Vector3(0, 0, 9000),
			"hills east": Vector3(7000, 0, -8000), "past the edge": Vector3(20000, 0, 20000),
			"in the town": Vector3(-2000, 0, 200)}
	for place in places:
		var at: Vector3 = places[place]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 2000, 0),
				at - Vector3(0, 2000, 0)))
		_check(not hit.is_empty() and hit.position.y > _world.fall_limit(),
				"solid ground %s (%s)" % [place, "%.0f m" % hit.position.y if not hit.is_empty() else "none"])


func _check_rings() -> void:
	var sky: SkyPath = _main.get_node("SkyPath")
	var space := _plane.get_world_3d().direct_space_state
	var near := true
	var clear := INF
	for i in SkyPath.POINTS.size():
		var p := sky.point(i)
		if Vector2(p.x - _frame.origin.x, p.z - _frame.origin.z).length() > 2500.0:
			near = false
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p - Vector3(0, 3000, 0)))
		if not hit.is_empty():
			clear = minf(clear, p.y - hit.position.y)
	_check(near, "every ring is within 2.5 km of the airport")
	_check(clear > SkyPath.RADIUS + 3.0, "every ring clears the ground (closest %.0f m)" % clear)
	_check(sky.point(0).distance_to(_frame * SkyPath.POINTS[0]) < 0.01, "rings follow the runway")


func _finish() -> bool:
	_main.free()
	FlightMain.world_path = FlightMain.TEST_FIELD
	print("CLARION FLIGHT CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
