class_name StallHorn
extends AudioStreamPlayer
## A beeping warning tone, made in code. Set sounding to start or stop it.

const MIX_RATE := 22050
const PITCH_HZ := 880.0
## One beep plus its gap, in seconds.
const CYCLE := 0.3

var sounding := false:
	set(on):
		if on == sounding:
			return
		sounding = on
		if is_inside_tree():
			if on:
				play()
			else:
				stop()


func _ready() -> void:
	stream = make_tone()
	volume_db = -10.0


## Looping beep: tone for the first 60% of each cycle, then quiet.
static func make_tone() -> AudioStreamWAV:
	var frames := int(MIX_RATE * CYCLE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / MIX_RATE
		var on := i < int(frames * 0.6)
		# Soft square wave: a sine plus a third of its third harmonic.
		var v := (sin(TAU * PITCH_HZ * t) + sin(TAU * PITCH_HZ * 3.0 * t) / 3.0) * 0.5 if on else 0.0
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = frames
	return wav
