class_name PlaneLook
extends Node3D
## Shapes that make the plane look like a high-wing trainer: rounded body narrowing to the
## tail, cowl and spinner, cabin windows, wing struts, wheel covers, swept fin, white with a
## red stripe. The ailerons, elevator and rudder tilt with the controls. Looks only; the
## collision shapes and the flight numbers live elsewhere.

const BODY := Color(0.93, 0.93, 0.9)
const TRIM := Color(0.75, 0.12, 0.1)
const DARK := Color(0.15, 0.15, 0.17)
const METAL := Color(0.6, 0.6, 0.62)
## See-through, so the pilot can look out and you can see the cockpit from outside.
const GLASS := Color(0.3, 0.42, 0.55, 0.3)
## How far the moving surfaces tilt at full stick, in radians (looks only).
const AILERON_TILT := 0.35
const ELEVATOR_TILT := 0.45
const RUDDER_TILT := 0.4
## Fin lean back, in radians.
const FIN_SWEEP := 0.5

var _propeller: Node3D
var _blades: Array[Node3D] = []
## A faint disc shown in place of the blades from the cockpit, where fast-turning blades
## would flicker.
var _prop_disc: MeshInstance3D
var _cockpit_view := false
## Outside shapes hidden from the pilot's seat: the glass (its tint would cover the view)
## and the cowl, which sits higher than the pilot's eyes. Cockpit draws its own cowl top.
var _outside_only: Array[Node3D] = []
var cockpit: Cockpit
## Hinges for the moving surfaces: left aileron, right aileron, elevator, rudder.
var aileron_left: Node3D
var aileron_right: Node3D
var elevator: Node3D
var rudder: Node3D


func _ready() -> void:
	_build_body()
	_build_wing()
	_build_tail()
	_build_gear()
	_build_propeller()
	cockpit = Cockpit.new()
	cockpit.name = "Cockpit"
	add_child(cockpit)


func _process(delta: float) -> void:
	var plane := get_parent() as Aircraft
	if plane == null:
		return
	if not plane.engine_out:
		_propeller.rotation.z += (6.0 + 60.0 * plane.engine_level) * delta
	var spin := 0.0 if plane.engine_out else plane.engine_level
	(_prop_disc.mesh.material as StandardMaterial3D).albedo_color.a = 0.05 + 0.15 * spin
	show_controls(plane.elevator, plane.aileron, plane.rudder)


## From the pilot's seat: swap the blades for a faint disc and draw the panel dials.
func set_cockpit_view(on: bool) -> void:
	_cockpit_view = on
	for blade in _blades:
		blade.visible = not on
	_prop_disc.visible = on
	for part in _outside_only:
		part.visible = not on
	cockpit.set_active(on)


func is_cockpit_view() -> bool:
	return _cockpit_view


## Tilts the surfaces like the real ones: stick back lifts the elevator, stick right lifts
## the right aileron and drops the left one, right rudder swings the rudder right.
func show_controls(pitch: float, roll: float, yaw: float) -> void:
	elevator.rotation.x = -clampf(pitch, -1.0, 1.0) * ELEVATOR_TILT
	aileron_right.rotation.x = -clampf(roll, -1.0, 1.0) * AILERON_TILT
	aileron_left.rotation.x = clampf(roll, -1.0, 1.0) * AILERON_TILT
	rudder.rotation.y = clampf(yaw, -1.0, 1.0) * RUDDER_TILT


func _build_body() -> void:
	# Cowl, cabin, then a long cone narrowing to the tail. Slightly taller than wide.
	var cowl := _tube(0.46, 0.56, 0.9, Vector3(0, -0.05, -2.45), BODY)
	# Its back end faces into the cabin and would block the pilot's view ahead.
	(cowl.mesh as CylinderMesh).cap_top = false
	_outside_only.append(cowl)
	_tube(0.56, 0.6, 2.6, Vector3(0, 0.0, -0.7), BODY)
	_tube(0.6, 0.16, 4.6, Vector3(0, 0.08, 2.9), BODY)
	# Cabin roof up to the wing.
	_box(Vector3(1.0, 0.3, 2.1), Vector3(0, 0.5, -0.75), BODY)
	# Windshield, leaning back, and side windows.
	var shield := _box(Vector3(0.86, 0.05, 0.75), Vector3(0, 0.42, -1.92), GLASS)
	shield.rotation.x = -0.75
	_outside_only.append(shield)
	for side in [-1.0, 1.0]:
		_outside_only.append(_box(Vector3(0.03, 0.36, 0.75), Vector3(side * 0.6, 0.3, -1.2), GLASS))
		_outside_only.append(_box(Vector3(0.03, 0.32, 0.65), Vector3(side * 0.6, 0.3, -0.25), GLASS))
		# Red stripe along the side, cabin then tapering with the tail cone.
		_bar(Vector3(side * 0.6, -0.12, -2.0), Vector3(side * 0.61, -0.12, 0.55), 0.03, 0.14, TRIM)
		_bar(Vector3(side * 0.6, -0.12, 0.6), Vector3(side * 0.17, 0.06, 5.15), 0.03, 0.12, TRIM)
		# Wing struts, from low on the body to under the wing.
		_bar(Vector3(side * 0.55, -0.3, -0.5), Vector3(side * 2.7, 0.6, -0.55), 0.07, 0.15, METAL)
	# Cowl front ring and air inlets.
	_outside_only.append(_tube(0.4, 0.46, 0.08, Vector3(0, -0.05, -2.92), DARK))


func _build_wing() -> void:
	# Main wing, ahead of the moving parts; trailing strip between the ailerons; red tips.
	_box(Vector3(11.0, 0.14, 1.15), Vector3(0, 0.68, -0.575), BODY)
	_box(Vector3(5.2, 0.1, 0.35), Vector3(0, 0.68, 0.175), BODY)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.45, 0.15, 1.5), Vector3(side * 5.3, 0.68, -0.4), TRIM)
	aileron_left = _hinge(Vector3(-3.8, 0.68, 0.0))
	aileron_right = _hinge(Vector3(3.8, 0.68, 0.0))
	for hinge in [aileron_left, aileron_right]:
		_box(Vector3(2.3, 0.09, 0.35), Vector3(0, 0, 0.175), BODY, hinge)


func _build_tail() -> void:
	# Stabiliser and elevator with red tips.
	_box(Vector3(3.4, 0.08, 0.6), Vector3(0, 0.2, 4.45), BODY)
	elevator = _hinge(Vector3(0, 0.2, 4.75))
	_box(Vector3(3.4, 0.07, 0.42), Vector3(0, 0, 0.21), BODY, elevator)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.25, 0.08, 0.42), Vector3(side * 1.6, 0.005, 0.21), TRIM, elevator)
	# Swept fin, leaning back, with the rudder on its back edge.
	var fin := _hinge(Vector3(0, 0.3, 4.3))
	fin.rotation.x = FIN_SWEEP
	_box(Vector3(0.08, 1.35, 0.7), Vector3(0, 0.67, 0.0), BODY, fin)
	rudder = _hinge(Vector3(0, 0.0, 0.35), fin)
	_box(Vector3(0.07, 1.3, 0.4), Vector3(0, 0.65, 0.2), TRIM, rudder)
	# Fillet where the fin meets the body.
	_box(Vector3(0.08, 0.25, 1.0), Vector3(0, 0.3, 4.0), BODY)


func _build_gear() -> void:
	# Nose leg with a covered wheel; main legs as sprung bars out to covered wheels.
	var nose := Vector3(0, -0.95, -1.6)
	_box(Vector3(0.08, 0.6, 0.08), nose + Vector3(0, 0.25, 0), METAL)
	_wheel(nose)
	for side in [-1.0, 1.0]:
		var mount := Vector3(side * 1.2, -0.95, 0.5)
		_bar(Vector3(side * 0.4, -0.45, 0.5), mount + Vector3(0, -0.1, 0), 0.08, 0.12, METAL)
		_wheel(mount)


func _wheel(mount: Vector3) -> void:
	var wheel := _cylinder(0.22, 0.15, mount + Vector3(0, -0.16, 0), DARK)
	wheel.rotation.z = PI / 2.0
	# Teardrop wheel cover, leaving the bottom of the tyre showing.
	var cover := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.material = _material(BODY)
	cover.mesh = mesh
	cover.scale = Vector3(0.22, 0.42, 0.8)
	cover.position = mount + Vector3(0, -0.08, 0.05)
	add_child(cover)


func _build_propeller() -> void:
	# Spinner stays with the prop; blades are twisted a little and thin at the tips.
	_propeller = Node3D.new()
	_propeller.position = Vector3(0, -0.05, -2.98)
	add_child(_propeller)
	var spinner := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.17
	cone.height = 0.38
	cone.material = _material(TRIM)
	spinner.mesh = cone
	spinner.rotation.x = -PI / 2.0
	spinner.position = Vector3(0, 0, -0.17)
	_propeller.add_child(spinner)
	_outside_only.append(spinner)
	for side in [-1.0, 1.0]:
		var blade := _box(Vector3(0.88, 0.13, 0.035), Vector3(side * 0.5, 0, -0.05), DARK, _propeller)
		blade.rotation.x = side * 0.25
		_box(Vector3(0.1, 0.13, 0.036), Vector3(side * 0.39, 0, 0), Color(0.9, 0.75, 0.15), blade)
		_blades.append(blade)
	_prop_disc = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.95
	disc.bottom_radius = 0.95
	disc.height = 0.01
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(0.2, 0.2, 0.22, 0.1)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material = haze
	_prop_disc.mesh = disc
	_prop_disc.rotation.x = PI / 2.0
	_prop_disc.position = Vector3(0, -0.05, -3.03)
	_prop_disc.visible = false
	add_child(_prop_disc)


func _hinge(at: Vector3, parent: Node3D = self) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


## A tube along z: front radius, back radius, length, centre. Slightly taller than wide.
func _tube(front: float, back: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	# The cylinder's top turns to face +z (the back) once rotated.
	mesh.top_radius = back
	mesh.bottom_radius = front
	mesh.height = length
	mesh.radial_segments = 20
	mesh.rings = 1
	mesh.material = _material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.x = PI / 2.0
	node.scale = Vector3(0.95, 1.0, 1.08)  # Scale before rotation: x stays x, z is height.
	add_child(node)
	return node


## A flat bar from one point to another: width across, depth up and down its face.
func _bar(from: Vector3, to: Vector3, width: float, depth: float, color: Color) -> MeshInstance3D:
	var node := _box(Vector3(width, depth, from.distance_to(to)), (from + to) / 2.0, color)
	var forward := (to - from).normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	node.basis = Basis.looking_at(forward, up)
	return node


func _box(size: Vector3, at: Vector3, color: Color, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node


func _cylinder(radius: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.material = _material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
	return node


func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
