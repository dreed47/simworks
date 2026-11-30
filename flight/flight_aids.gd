class_name FlightAids
extends Node
## How much the game helps you fly, from Noob (most help) to Expert (none). Same four levels
## as the driving game, kept apart in user://settings.cfg under [flight].
##
## Noob: wings level themselves and the nose holds steady when you let go of the stick, bank
##   stops at 45°, you can't pull the nose up far enough to stall, stall horn, sky path.
## Novice: wings level and nose hold, stall horn, sky path.
## Experienced: stall horn only.
## Expert: nothing. The red STALL sign shows at every level.
##
## The pilot hands its stick to adjust() each tick and flies what comes back.

## Sent when the level changes.
signal changed(level: int)

enum { NOOB, NOVICE, EXPERIENCED, EXPERT }
const NAMES := LearningLevel.NAMES
## What each level gives. bank_limit: most bank in degrees, 0 for no limit.
const LEVELS: Array[Dictionary] = [
	{"steady": true, "bank_limit": 45.0, "stall_guard": true, "horn": true, "path": true,
			"about": "wings level themselves, no stalls, sky path"},
	{"steady": true, "bank_limit": 0.0, "stall_guard": false, "horn": true, "path": true,
			"about": "wings level themselves, stall horn, sky path"},
	{"steady": false, "bank_limit": 0.0, "stall_guard": false, "horn": true, "path": false,
			"about": "stall horn only"},
	{"steady": false, "bank_limit": 0.0, "stall_guard": false, "horn": false, "path": false,
			"about": "no help"},
]
const SETTINGS_PATH := "user://settings.cfg"
## Stick closer to centre than this counts as let go.
const CENTRE := 0.1
## Aids that fly the plane only work above this air speed, in m/s.
const FLYING_SPEED := 15.0
## The stall guard keeps the wing this many degrees below its stall angle.
const GUARD_MARGIN_DEG := 4.0
## The horn sounds this many degrees before the stall.
const HORN_MARGIN_DEG := 2.0
## The nose hold keeps the nose between these angles, in degrees.
const HOLD_LOW_DEG := -10.0
const HOLD_HIGH_DEG := 15.0

@export var plane: Aircraft
## Optional. Shown at the levels that have it.
@export var sky_path: SkyPath
## Where the level is kept. Under tests it's in a temp folder (see SavePaths).
@export var settings_path := SETTINGS_PATH

var level := NOOB
## True while the nose hold has a target.
var holding_pitch := false
## Nose angle the hold keeps, in radians.
var pitch_target := 0.0
## True while the stall horn should sound.
var horn_on := false

var _horn: StallHorn


func _ready() -> void:
	level = load_level()
	_horn = StallHorn.new()
	add_child(_horn)
	if plane != null:
		plane.placed.connect(func(): holding_pitch = false)
	_apply()


func settings() -> Dictionary:
	return LEVELS[level]


func level_name() -> String:
	return NAMES[level]


func set_level(new_level: int) -> void:
	new_level = clampi(new_level, NOOB, EXPERT)
	if new_level == level:
		return
	level = new_level
	holding_pitch = false
	save_level()
	_apply()
	changed.emit(level)


## Stick in (pitch, roll), each -1 to 1. Gives back the elevator and aileron to fly.
func adjust(pitch: float, roll: float) -> Vector2:
	var s := settings()
	var flying := not plane.on_ground() and plane.air_speed() > FLYING_SPEED
	var w := plane.global_basis.orthonormalized().transposed() * plane.angular_velocity
	var pitch_rate := w.x
	var roll_rate := -w.z
	var bank := plane.bank_angle()
	var elevator := pitch
	var aileron := roll

	if s.steady and flying:
		if absf(roll) < CENTRE:
			aileron = clampf(-2.0 * bank - 0.5 * roll_rate, -1.0, 1.0)
		if absf(pitch) < CENTRE:
			if not holding_pitch:
				holding_pitch = true
				pitch_target = clampf(plane.pitch_angle(), deg_to_rad(HOLD_LOW_DEG), deg_to_rad(HOLD_HIGH_DEG))
			elevator = clampf(6.0 * (pitch_target - plane.pitch_angle()) - 1.5 * pitch_rate, -1.0, 1.0)
		else:
			holding_pitch = false
	else:
		holding_pitch = false

	if s.bank_limit > 0.0 and flying:
		var limit := deg_to_rad(s.bank_limit)
		if absf(bank) > limit and signf(aileron) == signf(bank):
			aileron = clampf(-2.0 * (bank - signf(bank) * limit) - 0.5 * roll_rate, -1.0, 1.0)

	if s.stall_guard and plane.air_speed() > 5.0:
		var edge := deg_to_rad(plane.setup.stall_angle_deg - GUARD_MARGIN_DEG)
		var aoa := plane.angle_of_attack
		elevator = minf(elevator, clampf(10.0 * (edge - aoa) - 1.5 * pitch_rate, -1.0, 1.0))
		elevator = maxf(elevator, clampf(10.0 * (-edge - aoa) - 1.5 * pitch_rate, -1.0, 1.0))
	return Vector2(elevator, aileron)


func _physics_process(_delta: float) -> void:
	if plane == null:
		return
	var near := absf(plane.angle_of_attack) > deg_to_rad(plane.setup.stall_angle_deg - HORN_MARGIN_DEG)
	horn_on = settings().horn and not plane.on_ground() and plane.air_speed() > 5.0 \
			and (near or plane.is_stalled())
	_horn.sounding = horn_on


## The saved level, or Noob if none is saved.
func load_level() -> int:
	var file := ConfigFile.new()
	if file.load(SavePaths.safe(settings_path)) != OK:
		return NOOB
	return clampi(int(file.get_value("flight", "level", NOOB)), NOOB, EXPERT)


func save_level() -> Error:
	var path := SavePaths.safe(settings_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := ConfigFile.new()
	file.load(path)  # Keep any other settings in the file.
	file.set_value("flight", "level", level)
	var err := file.save(path)
	if err != OK:
		push_warning("Could not save the flying level to %s: %s" % [path, error_string(err)])
	return err


func _apply() -> void:
	if sky_path != null:
		sky_path.active = settings().path
