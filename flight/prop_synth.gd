class_name PropSynth
extends RefCounted
## Makes propeller sound in code: the low beat of two blades passing, with a soft
## whoosh of air on each pass. More throttle makes it louder and harder.

const BLADES := 2
const FOLLOW := 20.0

var mix_rate: float
var _rpm := 700.0
var _power := 0.0
var _phase := 0.0
var _noise := 0.0
var _rng := RandomNumberGenerator.new()


func _init(rate: float, seed_value := 0) -> void:
	mix_rate = rate
	_rng.seed = seed_value


## Blade passes per second at this rpm: the main note.
static func blade_hz(rpm: float) -> float:
	return rpm / 60.0 * BLADES


## Returns `frames` stereo samples for the given prop speed and engine level (0 to 1).
func fill(frames: int, rpm: float, power: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	var follow := 1.0 - exp(-TAU * FOLLOW / mix_rate)
	var noise_follow := 1.0 - exp(-TAU * 700.0 / mix_rate)
	for i in frames:
		_rpm += (maxf(rpm, 0.0) - _rpm) * follow
		_power += (clampf(power, 0.0, 1.0) - _power) * follow
		_phase = fmod(_phase + blade_hz(_rpm) / mix_rate, 1.0)
		# Beat: a rounded thump each pass, plus its second harmonic for some edge.
		var beat := sin(TAU * _phase) + 0.35 * sin(2.0 * TAU * _phase)
		# Air whoosh, loudest just as a blade passes.
		_noise += (_rng.randf_range(-1.0, 1.0) - _noise) * noise_follow
		var swell := 0.5 + 0.5 * cos(TAU * _phase)
		var x := beat * (0.25 + 0.35 * _power) + _noise * swell * (0.3 + 0.9 * _power)
		var s := tanh(x * 1.2) * 0.7
		out[i] = Vector2(s, s)
	return out
