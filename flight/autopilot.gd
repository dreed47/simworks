class_name Autopilot
extends Node
## A simple autopilot that holds the height and heading the plane has when you turn it on.
## P or the B button turns it on and off. It only moves the stick: the throttle and rudder
## stay yours, so it does not change speed. Holding the stick well over takes over, and it
## lets go by itself in a stall or on the ground. A short tone sounds when it lets go.
##
## The pilot asks fly() for the stick while it is on.

## Sent when it turns on or off. why says what turned it off ("" when it turns on).
signal changed(on: bool, why: String)

## A stick held further than this from centre, as a fraction of full travel, for this long,
## in s, takes over. Short taps and nudges do not, so a brush of the stick or an arrow key
## leaves it on.
const TAKE_OVER := 0.6
const TAKE_OVER_TIME := 0.4
## It only turns on above this air speed, in m/s, and off the ground.
const FLYING_SPEED := 15.0
## Most bank it uses to turn back to the heading, in degrees, and degrees of bank per degree
## of heading off.
const MAX_BANK := 20.0
const BANK_PER_DEGREE := 1.5
## Most climb or sink it uses to get back to the height, in m/s (3 m/s is about 600 ft/min),
## and m/s per m of height off.
const MAX_CLIMB := 3.0
const CLIMB_PER_METRE := 0.25
## Nose angles it keeps between, in degrees.
const PITCH_LOW := -8.0
const PITCH_HIGH := 12.0
## It keeps the wing this many degrees below its stall angle.
const STALL_MARGIN := 4.0

@export var plane: Aircraft

var on := false
## Height and heading it holds: m above the world's zero, degrees.
var hold_height := 0.0
var hold_heading := 0.0

## Nose angle that gives level flight, learned while it flies, in radians.
var _trim := 0.0
## How long the stick has been held past TAKE_OVER, in s.
var _pushed := 0.0
var _tone: AudioStreamPlayer


func _ready() -> void:
	_tone = AudioStreamPlayer.new()
	_tone.stream = make_tone()
	_tone.volume_db = -8.0
	add_child(_tone)
	if plane != null:
		plane.placed.connect(func(): turn_off(""))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fly_autopilot"):
		toggle()


func toggle() -> void:
	if on:
		turn_off("")
	else:
		turn_on()


## Holds the height and heading the plane has now. Does nothing on the ground or too slow.
func turn_on() -> bool:
	if plane == null or plane.on_ground() or plane.air_speed() < FLYING_SPEED or plane.engine_out:
		changed.emit(false, "fly first")
		return false
	on = true
	hold_height = plane.altitude()
	hold_heading = plane.heading()
	_trim = plane.pitch_angle()
	_pushed = 0.0
	changed.emit(true, "")
	return true


## why: what turned it off, shown on screen. "" when you turned it off yourself.
func turn_off(why: String) -> void:
	if not on:
		return
	on = false
	if is_inside_tree():
		_tone.play()
	changed.emit(false, why)


## Called by the pilot each tick with the stick as you hold it. Gives back the elevator and
## aileron to fly, or turns itself off and gives back your stick.
func fly(pitch: float, roll: float, delta: float) -> Vector2:
	if not on:
		return Vector2(pitch, roll)
	_pushed = _pushed + delta if Vector2(pitch, roll).length() > TAKE_OVER else 0.0
	if _pushed >= TAKE_OVER_TIME:
		turn_off("stick moved")
		return Vector2(pitch, roll)
	if plane.on_ground():
		turn_off("on the ground")
		return Vector2(pitch, roll)
	if plane.is_stalled() or plane.engine_out:
		turn_off("too slow" if not plane.engine_out else "engine out")
		return Vector2(pitch, roll)

	var w := plane.global_basis.orthonormalized().transposed() * plane.angular_velocity
	var pitch_rate := w.x
	var roll_rate := -w.z

	# Heading: bank toward it, more the further off, then level out on it.
	var off := wrapf(hold_heading - plane.heading(), -180.0, 180.0)
	var bank := deg_to_rad(clampf(off * BANK_PER_DEGREE, -MAX_BANK, MAX_BANK))
	var aileron := clampf(2.0 * (bank - plane.bank_angle()) - 0.5 * roll_rate, -1.0, 1.0)

	# Height: pick a climb or sink rate toward it, and a nose angle that gives that rate.
	var want_climb := clampf((hold_height - plane.altitude()) * CLIMB_PER_METRE, -MAX_CLIMB, MAX_CLIMB)
	var climb_error := want_climb - plane.linear_velocity.y
	_trim = clampf(_trim + 0.004 * climb_error * delta, deg_to_rad(PITCH_LOW), deg_to_rad(PITCH_HIGH))
	var nose := clampf(_trim + 0.015 * climb_error, deg_to_rad(PITCH_LOW), deg_to_rad(PITCH_HIGH))
	var elevator := clampf(6.0 * (nose - plane.pitch_angle()) - 1.5 * pitch_rate, -1.0, 1.0)

	# Never pull into a stall, even when the throttle is too low to hold the height.
	var edge := deg_to_rad(plane.setup.stall_angle_deg - STALL_MARGIN)
	elevator = minf(elevator, clampf(10.0 * (edge - plane.angle_of_attack) - 1.5 * pitch_rate, -1.0, 1.0))
	return Vector2(elevator, aileron)


## What the screen shows while it is on.
func status_text() -> String:
	return "AUTOPILOT   %d ft   %03d°" % [
		roundi(maxf(0.0, hold_height - 1.2) * FlightHud.FEET / 10.0) * 10, roundi(hold_heading) % 360]


## Two falling notes, like a real autopilot letting go.
static func make_tone() -> AudioStreamWAV:
	const RATE := 22050
	var frames := int(RATE * 0.5)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / RATE
		var hz := 990.0 if t < 0.25 else 740.0
		var fade := 1.0 - fposmod(t, 0.25) / 0.25
		var v := sin(TAU * hz * t) * 0.5 * fade
		data.encode_s16(i * 2, int(v * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
