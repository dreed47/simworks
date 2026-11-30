extends SceneTree
## Headless check for the Watkins Glen short course: length, gates, hills, the road,
## and the car sitting on the start straight. Writes no files.
## Run: godot --headless --path . -s tests/glen_check.gd

const HZ := 120.0

var _failed := false
var _track: RoadTrack
var _car: Car
var _ticks := 0


func _initialize() -> void:
	_track = load("res://track/glen/glen.tscn").instantiate()
	root.add_child(_track)
	_car = load("res://car/car.tscn").instantiate()
	root.add_child(_car)


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks == 1:
		_car.place_at(_track.get_node("Spawn").global_transform)
	if _ticks == 2:
		_check_layout()
		_check_surfaces()
	if _ticks < int(HZ * 1.5):
		return false
	_check_car_on_road()
	print("GLEN CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _check_layout() -> void:
	var t := _track
	var lap := t.lap_length()
	_check(t.track_id == "glen", "track id is glen")
	_check(lap > 3700.0 and lap < 4200.0, "lap is 3.7 to 4.2 km (%.0f m)" % lap)
	_check(t.gate_count() == 7, "start line plus 6 checkpoints (%d gates)" % t.gate_count())
	_check(t.point_at(t.start_line_distance()).distance_to(t.gate(0).origin) < 0.01,
			"start gate is at the start line")
	_check(t.direction_at(t.start_line_distance()).dot(-t.gate(0).basis.z) > 0.95,
			"centreline runs the way the start line faces")
	_check(t.point_at(-1.0).distance_to(t.point_at(lap - 1.0)) < 0.01, "distance wraps round the lap")
	_check(_clockwise(), "the lap runs clockwise")
	var climb := 0.0
	var low := INF
	var high := -INF
	var s := 0.0
	while s < lap:
		var y := t.point_at(s).y
		climb = maxf(climb, absf(t.point_at(s + 10.0).y - y) / 10.0)
		low = minf(low, y)
		high = maxf(high, y)
		s += 10.0
	_check(high - low > 30.0, "road has real hills (%.0f m from lowest to highest)" % (high - low))
	_check(climb < 0.12, "no slope steeper than 12%% (steepest %.1f%%)" % (climb * 100.0))
	var last := -1.0
	var in_order := true
	for i in t.gate_count():
		var d := _distance_of(t.gate(i).origin)
		in_order = in_order and d > last
		last = d
	_check(in_order, "gates are in driving order")
	var trees := t.find_child("TreeCrowns", true, false) as MultiMeshInstance3D
	_check(trees != null and trees.multimesh.instance_count > 400, "trees stand back from the road")
	# The Ninety is a right-hander about 250 m up the straight. Sample into the corner.
	var straight := t.direction_at(t.start_line_distance())
	straight.y = 0.0
	straight = straight.normalized()
	var turn := t.direction_at(t.start_line_distance() + 320.0)
	turn.y = 0.0
	turn = turn.normalized()
	_check(turn.dot(straight.cross(Vector3.UP)) > 0.25, "the first corner, The Ninety, turns right")


func _check_surfaces() -> void:
	var t := _track
	var space := t.get_world_3d().direct_space_state
	for i in t.gate_count():
		if _ground_at(space, t.gate(i).origin) != "Road":
			_check(false, "gate %d is on the road" % i)
	_check(_ground_at(space, t.get_node("Spawn").global_position) == "Road", "spawn is on the road")
	var holes := 0
	var road_gaps := 0
	var s := 0.5
	while s < t.lap_length():
		var middle := t.point_at(s)
		var side := t.direction_at(s).cross(Vector3.UP).normalized()
		for x in range(-12, 13, 2):
			var hit := _ground_at(space, middle + side * x, 8.0)
			if hit == "":
				holes += 1
			elif absi(x) <= 4 and hit != "Road":
				road_gaps += 1
		s += 20.0
	_check(holes == 0, "ground beside the road, no holes (%d)" % holes)
	_check(road_gaps == 0, "road all the way across the middle (%d gaps)" % road_gaps)


func _check_car_on_road() -> void:
	var all_on_road := true
	for wheel in _car.wheels:
		all_on_road = all_on_road and wheel.on_ground and wheel.surface_grip == 1.0
	_check(all_on_road, "car settles on the road at the spawn point")
	_check(_car.linear_velocity.length() < 0.5, "car is still (%.2f m/s)" % _car.linear_velocity.length())


func _clockwise() -> bool:
	var area := 0.0
	var n := 80
	var lap := _track.lap_length()
	for i in n:
		var a := _track.point_at(lap * i / float(n))
		var b := _track.point_at(lap * (i + 1) / float(n))
		area += a.x * -b.z - b.x * -a.z
	return area < 0.0


func _distance_of(where: Vector3) -> float:
	var best := 0.0
	var best_gap := INF
	var s := 0.0
	while s < _track.lap_length():
		var gap := _track.point_at(s).distance_to(where)
		if gap < best_gap:
			best_gap = gap
			best = s
		s += 2.0
	return best


func _ground_at(space: PhysicsDirectSpaceState3D, where: Vector3, reach := 3.0) -> String:
	var query := PhysicsRayQueryParameters3D.create(where + Vector3.UP * reach, where - Vector3.UP * reach)
	query.exclude = [_car.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return ""
	return String(hit.collider.name)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
