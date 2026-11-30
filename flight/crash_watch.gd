class_name CrashWatch
extends Node
## Watches the plane for a crash: landing too hard, a wing tip or the nose hitting the
## ground, flipping over, or hitting the ground or a building too fast. Then: a bang, dust and
## smoke, the prop stops, the plane stays where it is, and a message says why. After
## RESET_SECONDS the flying game puts the plane back on the runway (see reset_due()).
## A firm landing on the wheels, or a slow scrape, is not a crash.

## Sinking faster than this when the wheels or the body touch is a crash, in m/s.
## 5.1 m/s is 1000 ft/min. Noob gets 1500 ft/min.
const SINK_LIMIT := 5.1
const NOOB_SINK_LIMIT := 7.6
## Body touching the ground with the wings banked more than this is a wing strike, in degrees.
const WING_STRIKE_DEG := 30.0
## Body touching with the nose further down than this is a nose-in, in degrees.
const NOSE_IN_DEG := 15.0
const RESET_SECONDS := 3.0
## No crash checks for this long after the plane is placed, in seconds.
const SETTLE_SECONDS := 0.5

signal crashed(reason: String)

@export var plane: Aircraft
## Optional. Noob landings may be harder before they count.
@export var aids: FlightAids

## Why the plane crashed, or "" while it's flying.
var reason := ""

var _was_on_ground := true
var _last_velocity := Vector3.ZERO
var _since_crash := 0.0
var _since_placed := 0.0
var _message: Label
var _bang: AudioStreamPlayer
var _effects: Node3D


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 44)
	_message.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 10)
	_message.set_anchors_preset(Control.PRESET_CENTER)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BOTH
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.visible = false
	layer.add_child(_message)
	_bang = AudioStreamPlayer.new()
	_bang.stream = make_bang()
	_bang.volume_db = -2.0
	add_child(_bang)
	if plane != null:
		plane.contact_monitor = true
		plane.max_contacts_reported = 8
		plane.placed.connect(func(): _since_placed = 0.0)


func is_crashed() -> bool:
	return reason != ""


## Sink speed that counts as a crash at the current help level, in m/s.
func sink_limit() -> float:
	return NOOB_SINK_LIMIT if aids != null and aids.level == FlightAids.NOOB else SINK_LIMIT


## True once the plane has sat crashed for RESET_SECONDS.
func reset_due() -> bool:
	return is_crashed() and _since_crash >= RESET_SECONDS


## Clears the crash before the plane is put back: lets it move, starts the engine, hides
## the message and the smoke.
func clear() -> void:
	reason = ""
	_since_crash = 0.0
	_since_placed = 0.0
	_message.visible = false
	if _effects != null:
		_effects.queue_free()
		_effects = null
	if plane != null:
		plane.freeze = false
		plane.engine_out = false
	_was_on_ground = true
	_last_velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if plane == null:
		return
	if is_crashed():
		_since_crash += delta
		return
	_since_placed += delta
	var why := ""
	if _since_placed >= SETTLE_SECONDS and not plane.is_placing():
		why = _check()
	_was_on_ground = plane.on_ground()
	_last_velocity = plane.linear_velocity
	if why != "":
		crash(why)


## What went wrong this tick, or "".
func _check() -> String:
	# Wheels touching after being in the air: the speed now is still from before the bump.
	if plane.on_ground() and not _was_on_ground and -plane.linear_velocity.y > sink_limit():
		return "Landed too hard"
	var state := PhysicsServer3D.body_get_direct_state(plane.get_rid())
	if state == null or state.get_contact_count() == 0:
		return ""
	# The body, wing or tail touched something. Contacts come from the last physics step,
	# so use the speed from before it.
	if plane.global_basis.y.y < 0.0:
		return "Flipped over"
	if absf(rad_to_deg(plane.bank_angle())) > WING_STRIKE_DEG:
		return "Wing hit the ground"
	if rad_to_deg(plane.pitch_angle()) < -NOSE_IN_DEG:
		return "Nose hit the ground"
	for i in state.get_contact_count():
		var into := absf(_last_velocity.dot(state.get_contact_local_normal(i)))
		if into > sink_limit():
			var other := state.get_contact_collider_object(i) as Node
			var name_ := "" if other == null else String(other.name).to_lower()
			if name_.contains("build") or name_.contains("house"):
				return "Hit a building"
			if name_.contains("tree"):
				return "Hit a tree"
			return "Hit the ground too hard"
	return ""


## Ends the flight here: bang, dust and smoke, prop stops, the plane stays put.
func crash(why: String) -> void:
	if is_crashed():
		return
	reason = why
	_since_crash = 0.0
	plane.engine_out = true
	plane.throttle = 0.0
	plane.engine_level = 0.0
	plane.linear_velocity = Vector3.ZERO
	plane.angular_velocity = Vector3.ZERO
	plane.set_deferred("freeze", true)
	_message.text = "Crashed: %s\nBack to the runway in a moment (R or Back: now)" % why
	_message.visible = true
	if _bang.is_inside_tree():
		_bang.play()
	_effects = _make_effects(plane.global_position)
	plane.get_parent().add_child(_effects)
	crashed.emit(why)


## A dust burst that settles and a column of grey smoke.
func _make_effects(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "CrashEffects"
	root.position = at
	var dust := _puff(Color(0.55, 0.47, 0.36), 40, 1.6, 1.0)
	dust.direction = Vector3.UP
	dust.spread = 80.0
	dust.initial_velocity_min = 3.0
	dust.initial_velocity_max = 8.0
	dust.gravity = Vector3(0, -4.0, 0)
	dust.one_shot = true
	root.add_child(dust)
	var smoke := _puff(Color(0.3, 0.3, 0.32), 30, 4.0, 0.15)
	smoke.direction = Vector3.UP
	smoke.spread = 15.0
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 3.0
	smoke.gravity = Vector3(0.4, 0.6, 0)
	root.add_child(smoke)
	return root


func _puff(color: Color, amount: int, life: float, burst: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.6
	mesh.height = 1.2
	mesh.radial_segments = 8
	mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.explosiveness = burst
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.5))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(color, 0.85))
	fade.set_color(1, Color(color, 0.0))
	p.color_ramp = fade
	p.emitting = true
	return p


## A short low bang: a thump plus noise that dies away, made in code.
static func make_bang() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 1.4)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := 0.0
	for i in frames:
		var t := float(i) / rate
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.12
		var thump := sin(TAU * (55.0 - 20.0 * t) * t) * exp(-6.0 * t)
		var v := tanh((thump * 1.2 + low * 3.0 * exp(-3.0 * t)) * 1.5) * 0.9
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
