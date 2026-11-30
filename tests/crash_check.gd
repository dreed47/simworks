extends SceneTree
## Headless check of crashes on the test field: a drop from high up is a crash that stops the
## engine, holds the plane still, shows why, and puts the plane back on the runway after a few
## seconds; a gentle touchdown is not a crash; a steep bank onto the ground is a wing strike;
## a firm touchdown counts on Experienced but not on Noob. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/crash_check.gd

## Height of the plane's middle above the ground when it rests on its wheels.
const REST_HEIGHT := 1.25

var _failed := false
var _main: FlightMain
var _plane: Aircraft
var _watch: CrashWatch
var _aids: FlightAids
var _spawn: Vector3
var _steps: Array[Callable] = []
var _wait := 0
var _crash_ticks := 0


func _initialize() -> void:
	FlightMain.world_path = FlightMain.TEST_FIELD
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)
	(_main.get_node("Pilot") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_plane = _main.get_node("Plane")
	_watch = _main.get_node("CrashWatch")
	_aids = _main.get_node("FlightAids")
	_steps = [
		func(): _drop(20.0, 0.0, 0.0),
		func(): _wait_for_crash(3.0),
		func():
			_check(_watch.reason == "Landed too hard", "drop from 20 m: \"%s\"" % _watch.reason)
			_check(_plane.engine_out and _plane.engine_level == 0.0, "crash stops the engine")
			_check(_plane.freeze, "crash holds the plane still")
			_check(_watch._message.visible and _watch._message.text.contains("Landed too hard"),
				"crash shows why")
			_check(_main.find_child("CrashEffects", true, false) != null, "crash makes dust and smoke")
			_wait = int(Engine.physics_ticks_per_second * 2.5),
		func():
			_check(_watch.is_crashed(), "plane still waits 2.5 s after the crash"),
		func(): _wait = int(Engine.physics_ticks_per_second * 1.0),
		func():
			_check(not _watch.is_crashed() and not _plane.freeze and not _plane.engine_out,
				"after 3 s the crash is cleared")
			_check(_plane.global_position.distance_to(_spawn) < 3.0,
				"after 3 s the plane is back on the runway (%.1f m away)" % _plane.global_position.distance_to(_spawn))
			_check(not _watch._message.visible, "message gone after reset")
			_wait = 30,
		func():
			_check(_main.find_child("CrashEffects", true, false) == null, "smoke gone after reset")
			_check(not _watch.is_crashed(), "sitting on the runway after a reset is no crash"),
		func(): _drop(0.25, 2.0, 0.0),
		func(): _wait = int(Engine.physics_ticks_per_second * 1.5),
		func(): _check(not _watch.is_crashed(), "gentle 2 m/s touchdown is no crash (\"%s\")" % _watch.reason),
		func(): _drop(4.1, 2.0, 60.0),
		func(): _wait_for_crash(2.0),
		func(): _check(_watch.reason == "Wing hit the ground", "60° bank onto the ground: \"%s\"" % _watch.reason),
		func():
			_aids.level = FlightAids.EXPERIENCED
			_drop(0.1, 6.3, 0.0),
		func(): _wait_for_crash(1.5),
		func(): _check(_watch.reason == "Landed too hard", "6.3 m/s on Experienced is a crash (\"%s\")" % _watch.reason),
		func():
			_aids.level = FlightAids.NOOB
			_drop(0.1, 6.3, 0.0),
		func(): _wait = int(Engine.physics_ticks_per_second * 1.5),
		func(): _check(not _watch.is_crashed(), "6.3 m/s on Noob is no crash (\"%s\")" % _watch.reason),
		func():
			_drop(0.1, 9.0, 0.0),
		func(): _wait_for_crash(1.5),
		func(): _check(_watch.reason == "Landed too hard", "9 m/s on Noob is a crash (\"%s\")" % _watch.reason),
	]


func _physics_process(_delta: float) -> bool:
	if _spawn == Vector3.ZERO:
		_spawn = (_main.get_node("World/Spawn") as Node3D).global_position
	if _wait > 0:
		_wait -= 1
		return false
	if _steps.is_empty():
		_main.free()
		print("CRASH CHECK " + ("FAILED" if _failed else "PASSED"))
		quit(1 if _failed else 0)
		return true
	(_steps.pop_front() as Callable).call()
	return false


## Clears any crash and puts the plane `gap` metres above resting on its wheels, banked by
## `bank` degrees, then starts it sinking at `sink` m/s once placed.
func _drop(gap: float, sink: float, bank: float) -> void:
	_main.reset()
	var where := Transform3D(Basis(Vector3.BACK, deg_to_rad(-bank)), _spawn + Vector3(0, gap, 0))
	_plane.place_at(where)
	_steps.push_front(func():
		_plane.linear_velocity = Vector3(0, -sink, 0)
		# Skip the settling time so the test needn't hold the plane up for half a second.
		_watch._since_placed = CrashWatch.SETTLE_SECONDS)
	_wait = 3


## Waits until a crash or `seconds`, whichever comes first.
func _wait_for_crash(seconds: float) -> void:
	_crash_ticks = int(Engine.physics_ticks_per_second * seconds)
	_steps.push_front(_poll_crash)


func _poll_crash() -> void:
	_crash_ticks -= 1
	if not _watch.is_crashed() and _crash_ticks > 0:
		_steps.push_front(_poll_crash)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
