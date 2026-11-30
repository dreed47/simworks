class_name PlaneSound
extends Node
## Plays the plane's engine, propeller and wind, mixed in code each frame. The engine is the
## car's four-cylinder EngineSynth at propeller speed (a trainer's prop turns with the
## crankshaft). PropSynth adds the low blade beat. M or D-pad down mutes all sound, the
## stall horn too.

const MIX_RATE := 22050.0
const BUFFER_SECONDS := 0.07
## Propeller speed at idle and at full throttle on the ground, in rpm.
const IDLE_RPM := 700.0
const FULL_RPM := 2400.0
## Extra rpm per m/s of air speed: the air turns the prop a little faster when flying fast.
const WINDMILL_RPM := 6.0
const MAX_RPM := 2700.0

@export var plane: Aircraft
## Volume for all game sound, in dB. 0 is full, -6 is about half as loud.
@export_range(-40, 6, 0.5) var volume_db := -6.0
@export_range(-40, 6, 0.5) var engine_db := -2.0
@export_range(-40, 6, 0.5) var prop_db := -4.0
@export_range(-40, 6, 0.5) var wind_db := -4.0

var muted := false

var _engine := EngineSynth.new(MIX_RATE, 1)
var _prop := PropSynth.new(MIX_RATE, 4)
var _wind := WindSynth.new(MIX_RATE, 3)
var _engine_player: AudioStreamPlayer
var _prop_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer


## Propeller rpm for an engine level (0 to 1) and air speed in m/s.
static func prop_rpm(engine_level: float, air_speed: float) -> float:
	var rpm := lerpf(IDLE_RPM, FULL_RPM, clampf(engine_level, 0.0, 1.0))
	return minf(rpm + WINDMILL_RPM * maxf(air_speed, 0.0), MAX_RPM)


func _ready() -> void:
	AudioServer.set_bus_volume_db(0, volume_db)
	muted = AudioServer.is_bus_mute(0)
	_engine_player = _make_player("Engine", engine_db)
	_prop_player = _make_player("Prop", prop_db)
	_wind_player = _make_player("Wind", wind_db)


func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)


func _process(_delta: float) -> void:
	# Skip while a menu has focus: the D-pad moves through it then.
	if Input.is_action_just_pressed("mute_sound") and get_viewport().gui_get_focus_owner() == null:
		toggle_mute()
	if plane == null:
		return
	if plane.engine_out:
		# Crashed: everything stops at once.
		for player in [_engine_player, _prop_player, _wind_player]:
			var quiet := PackedVector2Array()
			quiet.resize(_frames_needed(player))
			_push(player, quiet)
		return
	var speed := plane.air_speed()
	var rpm := prop_rpm(plane.engine_level, speed)
	var n := _frames_needed(_engine_player)
	if n > 0:
		_push(_engine_player, _engine.fill(n, rpm, plane.engine_level))
	n = _frames_needed(_prop_player)
	if n > 0:
		_push(_prop_player, _prop.fill(n, rpm, plane.engine_level))
	n = _frames_needed(_wind_player)
	if n > 0:
		_push(_wind_player, _wind.fill(n, speed))


func _make_player(player_name: String, db: float) -> AudioStreamPlayer:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = BUFFER_SECONDS
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	player.volume_db = db
	add_child(player)
	player.play()
	return player


func _frames_needed(player: AudioStreamPlayer) -> int:
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
	return playback.get_frames_available() if playback != null else 0


func _push(player: AudioStreamPlayer, frames: PackedVector2Array) -> void:
	(player.get_stream_playback() as AudioStreamGeneratorPlayback).push_buffer(frames)
