class_name Cockpit
extends Node3D
## The inside of the cabin, seen from the pilot's seat: a dark lining, the
## instrument panel with six working dials (PanelGauges), a glare shield, and two yokes
## that follow the stick. The outside shapes (PlaneLook) only show their outer faces, so
## these pieces fill in what you see from inside. Built by PlaneLook. All sizes in m, in
## the plane's own axes (-Z nose, +Y up).
## Layout adapted, with permission, from Flight Sim Starter's scripts/airframe.gd
## (https://github.com/mp3928482/flight-sim). See THIRD_PARTY_NOTICES.md.

## Where the pilot's eyes are: left seat, behind the panel.
const EYE := Vector3(-0.27, 0.45, -0.95)
## The pilot looks a little down, so the whole panel and the horizon both show, in degrees.
const EYE_TILT := -6.0
## Panel centre and lean (top tipped away from the pilot), in degrees.
const PANEL_AT := Vector3(0, 0.0, -1.66)
## The cabin lining runs from the firewall to the back seat; the sides stop at the window
## sills, and rise to the dash top under the windshield. In m.
const CABIN_FRONT := -1.95
const CABIN_BACK := 0.6
const SILL := 0.12
const DASH_TOP := 0.22
const LINING_STEPS := 24
## The white cowl top seen over the dash: its top line from the firewall to the nose, and
## its half-width, in m. Lower than the outside cowl, which would sit above the pilot's eyes.
const COWL_BACK := Vector2(-1.95, 0.3)
const COWL_FRONT := Vector2(-3.0, 0.16)
const COWL_HALF_WIDTH := 0.5
const COWL := Color(0.93, 0.93, 0.9)
const PANEL_LEAN := -12.0
## Yoke travel: stick fully back pulls the yoke this far toward you, in m; full roll turns
## it this far, in degrees.
const YOKE_TRAVEL := 0.08
const YOKE_TURN := 40.0

const PANEL := Color(0.2, 0.2, 0.22)
const DARK := Color(0.1, 0.1, 0.11)
const METAL := Color(0.6, 0.6, 0.62)

var gauges: PanelGauges
var yokes: Array[Node3D] = []

var _screen: SubViewport


func _ready() -> void:
	_build_cabin()
	_build_cowl()
	_build_panel(_plane())
	_build_yokes()
	set_active(false)


func _process(_delta: float) -> void:
	var plane := _plane()
	if plane != null:
		show_controls(plane.elevator, plane.aileron)


## Pulls the yokes back with the elevator and turns them with the ailerons.
func show_controls(pitch: float, roll: float) -> void:
	for yoke in yokes:
		yoke.position.z = yoke.get_meta("base_z") + clampf(pitch, -1.0, 1.0) * YOKE_TRAVEL
		yoke.rotation.z = -clampf(roll, -1.0, 1.0) * deg_to_rad(YOKE_TURN)


## Draws the dials only while someone sits in the cockpit.
func set_active(on: bool) -> void:
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on \
		else SubViewport.UPDATE_DISABLED
	gauges.set_process(on)


func is_active() -> bool:
	return gauges.is_processing()


## The plane this cockpit sits in: PlaneLook's parent.
func _plane() -> Aircraft:
	var look := get_parent()
	return look.get_parent() as Aircraft if look != null else null


func _build_cabin() -> void:
	# A dark lining inside the body's curve, from the floor up to the window sills, and a
	# firewall behind the panel. The outside body only shows its outer faces, so from
	# inside it would otherwise vanish. No frames or posts: the windows stay wide open.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var z := CABIN_FRONT
	while z < CABIN_BACK + 0.001:
		rings.append(_lining_ring(z))
		z += 0.1
	for r in rings.size() - 1:
		var a := rings[r]
		var b := rings[r + 1]
		for k in a.size() - 1:
			_quad(tool, a[k], a[k + 1], b[k + 1], b[k])
	# Firewall: the same curve, filled, just ahead of the panel.
	var wall := _lining_ring(CABIN_FRONT)
	var middle := Vector3(0, -0.1, CABIN_FRONT)
	for k in wall.size() - 1:
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(middle)
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(wall[k])
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(wall[k + 1])
	var lining := MeshInstance3D.new()
	lining.name = "Lining"
	lining.mesh = tool.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = PANEL
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	lining.material_override = m
	add_child(lining)


## One cross-section of the lining at z: the body's curve from one sill, round the
## bottom, to the other sill. The sill is higher at the front, under the windshield.
func _lining_ring(z: float) -> PackedVector3Array:
	var t := inverse_lerp(CABIN_FRONT, CABIN_BACK, z)
	var radius := lerpf(0.56, 0.6, t) * 0.97
	var rx := radius * 0.95
	var ry := radius * 1.08
	var sill := DASH_TOP if z < -1.55 else SILL
	var top := asin(clampf(sill / ry, -1.0, 1.0))
	var ring := PackedVector3Array()
	for k in LINING_STEPS + 1:
		# From the right sill down round the bottom to the left sill.
		var angle := lerpf(top, -PI - top, float(k) / LINING_STEPS)
		ring.append(Vector3(rx * cos(angle), ry * sin(angle), z))
	return ring


func _build_cowl() -> void:
	# The top half of a flattened tube, from the firewall forward, sloping down to the nose.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for step in 11:
		var t := step / 10.0
		var z := lerpf(COWL_BACK.x, COWL_FRONT.x, t)
		var top := lerpf(COWL_BACK.y, COWL_FRONT.y, t)
		var half := COWL_HALF_WIDTH * lerpf(1.0, 0.85, t)
		var ring := PackedVector3Array()
		for k in LINING_STEPS + 1:
			var angle := lerpf(0.0, PI, float(k) / LINING_STEPS)
			ring.append(Vector3(half * cos(angle), top - 0.3 + 0.3 * sin(angle), z))
		rings.append(ring)
	for r in rings.size() - 1:
		for k in LINING_STEPS:
			var a := rings[r][k]
			var b := rings[r][k + 1]
			var c := rings[r + 1][k + 1]
			var d := rings[r + 1][k]
			var up := (b - a).cross(d - a).normalized()
			if up.y < 0.0:
				up = -up
			for p in [a, c, b, a, d, c]:
				tool.set_normal(up)
				tool.add_vertex(p)
	var cowl := MeshInstance3D.new()
	cowl.name = "CowlTop"
	cowl.mesh = tool.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = COWL
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cowl.material_override = m
	add_child(cowl)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, b, c, a, c, d]:
		# Faces inward, toward the middle of the cabin.
		tool.set_normal(Vector3(-p.x, -p.y, 0).normalized())
		tool.add_vertex(p)


func _build_panel(plane: Aircraft) -> void:
	var panel := Node3D.new()
	panel.name = "Panel"
	panel.position = PANEL_AT
	panel.rotation_degrees.x = PANEL_LEAN
	add_child(panel)
	_box(Vector3(0.88, 0.38, 0.06), Vector3.ZERO, PANEL, panel)
	# Radio stack on the right, like a real trainer.
	_box(Vector3(0.18, 0.3, 0.01), Vector3(0.25, -0.01, 0.031), DARK, panel)
	for k in 4:
		_box(Vector3(0.14, 0.035, 0.005), Vector3(0.25, 0.1 - k * 0.065, 0.037), METAL, panel)
	# Glare shield along the top of the panel.
	_box(Vector3(0.8, 0.03, 0.16), Vector3(0, 0.2, -0.05), PANEL, panel)

	# The six dials, drawn live into a picture shown on the panel in front of the pilot.
	_screen = SubViewport.new()
	_screen.size = PanelGauges.PICTURE
	_screen.disable_3d = true
	gauges = PanelGauges.new()
	gauges.plane = plane
	_screen.add_child(gauges)
	add_child(_screen)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5 * PanelGauges.PICTURE.y / PanelGauges.PICTURE.x)
	var face := StandardMaterial3D.new()
	face.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	face.albedo_texture = _screen.get_texture()
	face.albedo_color = Color(0.85, 0.85, 0.85)
	quad.material = face
	var dials := MeshInstance3D.new()
	dials.name = "Dials"
	dials.mesh = quad
	dials.position = Vector3(-0.18, 0.0, 0.032)
	panel.add_child(dials)


func _build_yokes() -> void:
	# Pilot and co-pilot yokes, low enough not to hide the dials.
	for x in [-0.25, 0.25]:
		var yoke := Node3D.new()
		yoke.position = Vector3(x, -0.06, -1.42)
		yoke.set_meta("base_z", yoke.position.z)
		add_child(yoke)
		_box(Vector3(0.03, 0.03, 0.26), Vector3(0, 0, -0.13), METAL, yoke)
		_box(Vector3(0.3, 0.035, 0.03), Vector3.ZERO, DARK, yoke)
		for grip in [-0.15, 0.15]:
			_box(Vector3(0.035, 0.13, 0.04), Vector3(grip, 0.05, 0), DARK, yoke)
		yokes.append(yoke)


func _box(size: Vector3, at: Vector3, color: Color, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node
