extends SceneTree
## Headless check of the plane's looks and sound: the moving surfaces tilt the right way with
## the controls, the prop note rises with throttle and air speed, the flight scene has plane
## sound with three players, and mute works. Touches no files.
## Run: godot --headless --path . --fixed-fps 120 -s tests/plane_look_sound_check.gd

const RATE := 22050.0

var _failed := false
var _main: Node


func _initialize() -> void:
	_main = load("res://flight/flight_main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_check_look()
	_check_rpm()
	_check_synths()
	_check_scene_sound()
	_main.free()
	print("PLANE LOOK SOUND CHECK " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
	return true


func _check_look() -> void:
	var look := _main.get_node("Plane/Look") as PlaneLook
	_check(look != null, "plane has its look")
	look.show_controls(1.0, 1.0, 1.0)
	var elevator_edge := look.elevator.global_transform * Vector3(0, 0, 0.4)
	var right_edge := look.aileron_right.global_transform * Vector3(0, 0, 0.35)
	var left_edge := look.aileron_left.global_transform * Vector3(0, 0, 0.35)
	var rudder_edge := look.rudder.global_transform * Vector3(0, 0.6, 0.4)
	var plane := look.get_parent() as Node3D
	var up := plane.global_basis.y
	var right := plane.global_basis.x
	_check((elevator_edge - look.elevator.global_position).dot(up) > 0.1,
		"stick back lifts the elevator's back edge")
	_check((right_edge - look.aileron_right.global_position).dot(up) > 0.05,
		"stick right lifts the right aileron")
	_check((left_edge - look.aileron_left.global_position).dot(up) < -0.05,
		"stick right drops the left aileron")
	_check((rudder_edge - look.rudder.global_position).dot(right) > 0.1,
		"right rudder swings the rudder right")
	look.show_controls(0.0, 0.0, 0.0)
	_check(absf(look.elevator.rotation.x) < 0.001 and absf(look.rudder.rotation.y) < 0.001,
		"surfaces centre with the stick")
	_check(look.get_child_count() > 30, "look is more than a few boxes (%d parts)" % look.get_child_count())


func _check_rpm() -> void:
	var idle := PlaneSound.prop_rpm(0.0, 0.0)
	var full := PlaneSound.prop_rpm(1.0, 0.0)
	var flying := PlaneSound.prop_rpm(1.0, 50.0)
	_check(idle < 900.0 and full > 2000.0, "prop rpm %.0f at idle, %.0f at full" % [idle, full])
	_check(flying > full and flying <= PlaneSound.MAX_RPM, "air speed spins the prop a bit faster")


func _check_synths() -> void:
	var quiet := _rms(_settled(PropSynth.new(RATE, 4), 700.0, 0.0))
	var loud := _rms(_settled(PropSynth.new(RATE, 4), 2400.0, 1.0))
	_check(quiet > 0.02, "prop audible at idle (level %.3f)" % quiet)
	_check(loud > quiet * 1.5, "full throttle prop louder (%.3f against %.3f)" % [loud, quiet])
	_check(_peak(_settled(PropSynth.new(RATE, 4), 2700.0, 1.0)) <= 1.0, "prop never clips")
	var engine := EngineSynth.new(RATE, 1)
	engine.fill(int(RATE * 0.5), 2700.0, 1.0)
	_check(_peak(engine.fill(int(RATE * 0.2), 2700.0, 1.0)) <= 1.0, "engine never clips at prop rpm")


func _check_scene_sound() -> void:
	var sound := _main.get_node_or_null("PlaneSound") as PlaneSound
	_check(sound != null and sound.plane == _main.get_node("Plane"), "flight scene has plane sound")
	if sound == null:
		return
	_check(sound.find_children("*", "AudioStreamPlayer", false, false).size() == 3,
		"three sounds: engine, prop, wind")
	var was := AudioServer.is_bus_mute(0)
	sound.toggle_mute()
	var flipped := AudioServer.is_bus_mute(0) != was
	sound.toggle_mute()
	_check(flipped and AudioServer.is_bus_mute(0) == was, "mute turns all sound off and on")


func _settled(synth: PropSynth, rpm: float, power: float) -> PackedVector2Array:
	synth.fill(int(RATE * 0.5), rpm, power)
	return synth.fill(int(RATE * 0.2), rpm, power)


func _rms(samples: PackedVector2Array) -> float:
	var sum := 0.0
	for s in samples:
		sum += s.x * s.x
	return sqrt(sum / maxf(samples.size(), 1))


func _peak(samples: PackedVector2Array) -> float:
	var most := 0.0
	for s in samples:
		most = maxf(most, absf(s.x))
	return most


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failed = true
