class_name SkyPath
extends Node3D
## Big rings in the sky to fly through: take off north, fly a loop around the field to the
## west, then line up with the runway to land. The next ring is bright, the rest are dim.
## Starts again when the plane is put back at the start.

## Ring centres, in order, in the runway frame (see set_frame). On the test field that is the
## world: the runway runs north (-Z) from z 500 to z -500.
const POINTS: Array[Vector3] = [
	Vector3(0, 60, -750),       # climb out
	Vector3(0, 120, -1250),
	Vector3(-450, 150, -1550),  # turn left
	Vector3(-950, 150, -1000),  # fly south, beside the field
	Vector3(-950, 150, 0),
	Vector3(-950, 140, 900),
	Vector3(-500, 120, 1450),   # turn back toward the runway
	Vector3(0, 90, 1550),       # lined up
	Vector3(0, 50, 1150),
	Vector3(0, 20, 750),        # just before the runway
]
## Inside radius of a ring, in m.
const RADIUS := 15.0
## Passing the ring's plane this close to its centre counts, in m. Generous on purpose.
const CATCH := 40.0
const NEXT_COLOR := Color(1.0, 0.55, 0.1)
const LATER_COLOR := Color(1.0, 1.0, 1.0, 0.25)
const DONE_COLOR := Color(0.3, 0.9, 0.4, 0.15)

@export var plane: Aircraft
## Rings show and count only while active.
@export var active := true:
	set(on):
		active = on
		visible = on

## Index of the ring to fly through next. Equal to POINTS.size() when all are done.
var next := 0

var _rings: Array[MeshInstance3D] = []
var _normals: Array[Vector3] = []
var _last_side := NAN
var _frame := Transform3D.IDENTITY
var _mesh: TorusMesh


func _ready() -> void:
	_mesh = TorusMesh.new()
	_mesh.inner_radius = RADIUS
	_mesh.outer_radius = RADIUS + 1.5
	_mesh.rings = 48
	_mesh.ring_segments = 12
	_build()
	if plane != null:
		plane.placed.connect(restart)
	restart()


## Moves the path to a runway: frame's origin is the runway's middle at its height, and its
## -Z runs along the runway the way the plane takes off. POINTS are given in that frame.
func set_frame(frame: Transform3D) -> void:
	_frame = frame
	_build()
	restart()


## Centre of ring i in the world.
func point(i: int) -> Vector3:
	return _frame * POINTS[i]


func _build() -> void:
	for ring in _rings:
		ring.free()
	_rings.clear()
	_normals.clear()
	var start := _frame * Vector3(0, 0, 470)
	for i in POINTS.size():
		var before := start if i == 0 else point(i - 1)
		var after := point(i) + (point(i) - before) if i == POINTS.size() - 1 else point(i + 1)
		var along := (after - before).normalized()
		_normals.append(along)
		var ring := MeshInstance3D.new()
		ring.mesh = _mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A torus lies flat around its Y axis; turn Y to point along the path.
		var side := along.cross(Vector3.UP).normalized()
		var up := side.cross(along).normalized()
		ring.transform = Transform3D(Basis(side, along, up), point(i))
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = mat
		add_child(ring)
		_rings.append(ring)


func restart() -> void:
	next = 0
	_last_side = NAN
	_paint()


func done() -> bool:
	return next >= POINTS.size()


## "Ring 3 of 10", "Sky path done", or "" when the path is off.
func status_text() -> String:
	if not active:
		return ""
	if done():
		return "Sky path done. Land on the runway."
	return "Fly through ring %d of %d" % [next + 1, POINTS.size()]


func _physics_process(_delta: float) -> void:
	if plane != null and active:
		track(plane.global_position)


## Feeds one plane position. Counts the next ring when the plane crosses it close enough.
func track(pos: Vector3) -> void:
	if done():
		return
	var side := _normals[next].dot(pos - point(next))
	if _last_side < 0.0 and side >= 0.0:
		var off := (pos - point(next)) - _normals[next] * side
		if off.length() < CATCH:
			next += 1
			_paint()
			_last_side = NAN if done() else _normals[next].dot(pos - point(next))
			return
	_last_side = side


func _paint() -> void:
	for i in _rings.size():
		var mat: StandardMaterial3D = _rings[i].material_override
		mat.albedo_color = NEXT_COLOR if i == next else (DONE_COLOR if i < next else LATER_COLOR)
