extends Node3D
## Simple shapes that make the plane look like a high-wing trainer. Looks only; the
## collision shapes and the flight numbers live elsewhere.

const BODY := Color(0.93, 0.93, 0.9)
const TRIM := Color(0.75, 0.12, 0.1)
const DARK := Color(0.15, 0.15, 0.17)
const GLASS := Color(0.35, 0.5, 0.65)

var _propeller: Node3D


func _ready() -> void:
	# Fuselage, cabin glass, cowling.
	_box(Vector3(1.1, 1.2, 4.0), Vector3(0, 0, -0.3), BODY)
	_box(Vector3(0.7, 0.8, 3.4), Vector3(0, 0.15, 3.3), BODY)
	_box(Vector3(1.12, 0.5, 1.4), Vector3(0, 0.35, -0.6), GLASS)
	_box(Vector3(0.9, 0.9, 0.6), Vector3(0, -0.05, -2.55), TRIM)
	# High wing with red tips, and its struts.
	_box(Vector3(11.0, 0.15, 1.5), Vector3(0, 0.68, -0.4), BODY)
	_box(Vector3(0.6, 0.16, 1.52), Vector3(-5.2, 0.68, -0.4), TRIM)
	_box(Vector3(0.6, 0.16, 1.52), Vector3(5.2, 0.68, -0.4), TRIM)
	for side in [-1.0, 1.0]:
		var strut := _box(Vector3(0.08, 1.4, 0.15), Vector3(side * 1.6, 0.05, -0.3), DARK)
		strut.rotation.z = side * 1.05
	# Tail: horizontal and vertical.
	_box(Vector3(3.4, 0.1, 1.0), Vector3(0, 0.3, 4.6), BODY)
	_box(Vector3(0.1, 1.4, 1.1), Vector3(0, 1.0, 4.7), TRIM)
	# Landing gear legs and wheels.
	for mount in [Vector3(0, -0.95, -1.6), Vector3(-1.2, -0.95, 0.5), Vector3(1.2, -0.95, 0.5)]:
		_box(Vector3(0.08, 0.5, 0.08), mount + Vector3(0, 0.15, 0), DARK)
		var wheel := _cylinder(0.22, 0.15, mount + Vector3(0, -0.16, 0), DARK)
		wheel.rotation.z = PI / 2.0
	# Propeller, spun in _process.
	_propeller = Node3D.new()
	_propeller.position = Vector3(0, -0.05, -2.9)
	add_child(_propeller)
	var blade := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.9, 0.12, 0.04)
	mesh.material = _material(DARK)
	blade.mesh = mesh
	_propeller.add_child(blade)


func _process(delta: float) -> void:
	var plane := get_parent() as Aircraft
	if plane == null:
		return
	_propeller.rotation.z += (6.0 + 60.0 * plane.engine_level) * delta


func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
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
	return m
