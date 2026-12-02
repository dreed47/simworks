class_name FlightTerrain
extends Node3D
## Ground to fly over, built in code from a data file made by tools/clarion/build_flight.py:
## hills coloured by land cover (woods, fields, town, water), a runway, and flat ground past
## the edge so you never fly off the world. The town's own detailed map sits on top of it.
##
## Makes three markers for the flying game:
##   Spawn      the plane's start on the runway, -Z along the runway
##   PathFrame  the sky path's frame: runway middle at runway height, -Z along the runway
## and fall_limit() for how low the plane can go before it's put back.

const TILE_CELLS := 50
const COLOURS := {
	0: Color(0.42, 0.55, 0.28),  # open grass
	1: Color(0.15, 0.3, 0.13),  # woods
	2: Color(0.2, 0.35, 0.5),  # water
	3: Color(0.45, 0.47, 0.4),  # town
	4: Color(0.6, 0.62, 0.32),  # fields
}
const FAR_COLOUR := Color(0.25, 0.38, 0.2)
const RUNWAY_COLOUR := Color(0.22, 0.22, 0.23)
const PAINT_COLOUR := Color(0.95, 0.95, 0.92)
const SURFACE := {"grip": 0.6, "rolling_resistance": 0.06}
const RUNWAY_SURFACE := {"grip": 1.0, "rolling_resistance": 0.0}
## Flat ground past the edge reaches this far out from the middle, each way.
const FAR_SIZE := 200000.0
## The plane starts this far in from the runway's end, and this high (its wheels touch).
const SPAWN_IN := 30.0
const SPAWN_HEIGHT := 1.25

@export_file("*.json") var data_path := "res://track/clarion/flight.json"

var data := {}
var _heights := PackedFloat32Array()
var _cover := PackedByteArray()
var _cell := 40.0
var _x0 := 0.0
var _z0 := 0.0
var _width := 0
var _depth := 0
var _deep := -200.0
var _material: StandardMaterial3D


func _ready() -> void:
	if not _load():
		return
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.95
	_build_ground()
	_build_edges()
	_build_runway()


## Lowest the plane may go before it's put back at the start, in m.
func fall_limit() -> float:
	return float(data.terrain.lowest) - 40.0


## Runway length from end to end, in m.
func runway_length() -> float:
	var rw: Dictionary = data.runway
	return Vector3(rw.a[0], rw.a[1], rw.a[2]).distance_to(Vector3(rw.b[0], rw.b[1], rw.b[2]))


func runway_top() -> float:
	return float(data.runway.a[1])


func _load() -> bool:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	if not parsed is Dictionary:
		push_error("can't read %s" % data_path)
		return false
	data = parsed
	var t: Dictionary = data.terrain
	_cell = t.cell
	_x0 = t.x0
	_z0 = t.z0
	_width = int(t.width)
	_depth = int(t.depth)
	_deep = t.deep
	var dir := data_path.get_base_dir()
	_heights = FileAccess.get_file_as_bytes(dir.path_join(t.file)).to_float32_array()
	_cover = FileAccess.get_file_as_bytes(dir.path_join(t.cover_file))
	if _heights.size() != _width * _depth or _cover.size() != _width * _depth:
		push_error("%s: ground data doesn't match" % data_path)
		return false
	return true


func _height(c: int, r: int) -> float:
	return _heights[clampi(r, 0, _depth - 1) * _width + clampi(c, 0, _width - 1)]


## True where the town map has its own ground and ours is pushed out of sight.
func _hidden(c: int, r: int) -> bool:
	return _height(c, r) < _deep + 1.0


## Ground in square tiles: a mesh with land-cover colours to see, and a height map to land on.
func _build_ground() -> void:
	var body := _body("Ground", SURFACE)
	var side := TILE_CELLS + 1
	var tiles_x := ceili((_width - 1) / float(TILE_CELLS))
	var tiles_z := ceili((_depth - 1) / float(TILE_CELLS))
	for tz in tiles_z:
		for tx in tiles_x:
			var c0 := tx * TILE_CELLS
			var r0 := tz * TILE_CELLS
			var map := PackedFloat32Array()
			map.resize(side * side)
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var colours := PackedColorArray()
			vertices.resize(side * side)
			normals.resize(side * side)
			colours.resize(side * side)
			for k in side:
				for i in side:
					var c := c0 + i
					var r := r0 + k
					var h := _height(c, r)
					map[k * side + i] = h / _cell
					vertices[k * side + i] = Vector3(_x0 + c * _cell, h, _z0 + r * _cell)
					var dx := _height(c + 1, r) - _height(c - 1, r)
					var dz := _height(c, r + 1) - _height(c, r - 1)
					normals[k * side + i] = Vector3(-dx, 2.0 * _cell, -dz).normalized()
					colours[k * side + i] = _colour(c, r)
			var indices := PackedInt32Array()
			for k in TILE_CELLS:
				for i in TILE_CELLS:
					var c := c0 + i
					var r := r0 + k
					if c + 1 >= _width or r + 1 >= _depth:
						continue
					if _hidden(c, r) or _hidden(c + 1, r) or _hidden(c, r + 1) or _hidden(c + 1, r + 1):
						continue
					var v := k * side + i
					indices.append_array([v, v + 1, v + side, v + 1, v + side + 1, v + side])
			if not indices.is_empty():
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				arrays[Mesh.ARRAY_NORMAL] = normals
				arrays[Mesh.ARRAY_COLOR] = colours
				arrays[Mesh.ARRAY_INDEX] = indices
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var tile := MeshInstance3D.new()
				tile.name = "Ground%d_%d" % [tx, tz]
				tile.mesh = mesh
				tile.material_override = _material
				add_child(tile)
			# The height map is centred on its shape; scaling it by the cell size scales the
			# heights too, which is why they were divided by it above. Past the last row and
			# column the map repeats the edge.
			var shape := HeightMapShape3D.new()
			shape.map_width = side
			shape.map_depth = side
			shape.map_data = map
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.transform = Transform3D(Basis.from_scale(Vector3.ONE * _cell),
					Vector3(_x0 + (c0 + TILE_CELLS / 2.0) * _cell, 0.0, _z0 + (r0 + TILE_CELLS / 2.0) * _cell))
			body.add_child(collision)


## Land-cover colour with a little variation, so big areas of one colour don't look flat.
func _colour(c: int, r: int) -> Color:
	var base: Color = COLOURS.get(_cover[clampi(r, 0, _depth - 1) * _width + clampi(c, 0, _width - 1)], COLOURS[0])
	var n := sin(c * 12.9898 + r * 78.233) * 43758.5453
	var shade := 0.92 + 0.12 * (n - floorf(n))
	return Color(base.r * shade, base.g * shade, base.b * shade)


## Flat ground all round, at the lowest height, and walls from the edge of the hills down
## to it, so there's no gap to see through at the edge.
func _build_edges() -> void:
	var low := float(data.terrain.lowest) - 0.5
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	paint.set_color(FAR_COLOUR)
	var x1 := _x0 + (_width - 1) * _cell
	var z1 := _z0 + (_depth - 1) * _cell
	var mid := Vector3((_x0 + x1) / 2.0, low, (_z0 + z1) / 2.0)
	var half := FAR_SIZE / 2.0
	var corners := [Vector3(mid.x - half, low, mid.z - half), Vector3(mid.x + half, low, mid.z - half),
			Vector3(mid.x + half, low, mid.z + half), Vector3(mid.x - half, low, mid.z + half)]
	paint.set_normal(Vector3.UP)
	for v in [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]:
		paint.add_vertex(v)
	var edges := []
	for c in _width - 1:
		edges.append([Vector2i(c, 0), Vector2i(c + 1, 0)])
		edges.append([Vector2i(c + 1, _depth - 1), Vector2i(c, _depth - 1)])
	for r in _depth - 1:
		edges.append([Vector2i(_width - 1, r), Vector2i(_width - 1, r + 1)])
		edges.append([Vector2i(0, r + 1), Vector2i(0, r)])
	for e in edges:
		var a := _vertex(e[0])
		var b := _vertex(e[1])
		var normal := (b - a).cross(Vector3.DOWN).normalized()
		paint.set_normal(normal)
		for v in [a, b, Vector3(b.x, low, b.z), a, Vector3(b.x, low, b.z), Vector3(a.x, low, a.z)]:
			paint.add_vertex(v)
	var far := MeshInstance3D.new()
	far.name = "FarGround"
	far.mesh = paint.commit()
	far.material_override = _material
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	var body := _body("FarGroundBody", SURFACE)
	# A thin box, not a WorldBoundaryShape3D: Jolt makes that only a couple of km wide.
	var shape := BoxShape3D.new()
	shape.size = Vector3(FAR_SIZE, 10.0, FAR_SIZE)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(mid.x, low - 5.0, mid.z)
	body.add_child(collision)


func _vertex(at: Vector2i) -> Vector3:
	return Vector3(_x0 + at.x * _cell, _height(at.x, at.y), _z0 + at.y * _cell)


## The runway: a slab with its top at the runway height and its foot under the ground, with
## white end bars and a dashed centre line. Also places the Spawn and PathFrame markers.
func _build_runway() -> void:
	var rw: Dictionary = data.runway
	var a := Vector3(rw.a[0], rw.a[1], rw.a[2])
	var b := Vector3(rw.b[0], rw.b[1], rw.b[2])
	var length := a.distance_to(b)
	var forward := (b - a).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	# -Z along the runway from a to b, as the plane and the sky path expect.
	var basis := Basis(right, Vector3.UP, -forward)
	var middle := (a + b) / 2.0
	var top := a.y
	var depth := top - float(rw.pad_bottom)
	var width := float(rw.width)

	var body := _body("Runway", RUNWAY_SURFACE)
	var slab := BoxShape3D.new()
	slab.size = Vector3(width, depth, length)
	var collision := CollisionShape3D.new()
	collision.shape = slab
	collision.transform = Transform3D(basis, middle - Vector3(0, depth / 2.0, 0))
	body.add_child(collision)
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = slab.size
	var slab_view := MeshInstance3D.new()
	slab_view.name = "RunwaySlab"
	slab_view.mesh = slab_mesh
	slab_view.material_override = _plain(RUNWAY_COLOUR)
	slab_view.transform = collision.transform
	add_child(slab_view)

	var paint := MultiMeshInstance3D.new()
	paint.name = "RunwayPaint"
	var marks: Array[Transform3D] = []
	var dash := 30.0
	var gap := 20.0
	var along := 60.0
	while along + dash < length - 60.0:
		marks.append(_mark(basis, a + forward * (along + dash / 2.0), Vector3(0.9, 0.03, dash), top))
		along += dash + gap
	for end in [a + forward * 4.0, b - forward * 4.0]:
		marks.append(_mark(basis, end, Vector3(width - 2.0, 0.03, 3.0), top))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = BoxMesh.new()
	multi.instance_count = marks.size()
	for i in marks.size():
		multi.set_instance_transform(i, marks[i])
	paint.multimesh = multi
	paint.material_override = _plain(PAINT_COLOUR)
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paint)

	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.transform = Transform3D(basis, a + forward * SPAWN_IN + Vector3(0, SPAWN_HEIGHT, 0))
	add_child(spawn)
	var frame := Marker3D.new()
	frame.name = "PathFrame"
	frame.transform = Transform3D(basis, middle)
	add_child(frame)


## A paint mark: a box of the given size, lying on the runway top, turned with the runway.
func _mark(basis: Basis, at: Vector3, size: Vector3, top: float) -> Transform3D:
	return Transform3D(basis.scaled_local(size), Vector3(at.x, top + size.y / 2.0, at.z))


func _body(body_name: String, surface: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.set_meta("grip", surface.grip)
	body.set_meta("rolling_resistance", surface.rolling_resistance)
	add_child(body)
	return body


func _plain(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material
