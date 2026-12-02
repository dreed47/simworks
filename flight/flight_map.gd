class_name FlightMap
extends CourseMap
## Small map in the top-right corner for flying, north up: the runway, the sky-path rings
## (the next one orange) and the plane as a yellow arrow. Past the map's edge the arrow
## sticks to the edge, pointing the way the plane faces.
## N or D-pad left turns it on and off.

## Space around the runway and the rings on the map, in m.
const AROUND := 300.0
const NEXT_RING := Color(1.0, 0.55, 0.1)
const LATER_RING := Color(1.0, 1.0, 1.0, 0.7)
const DONE_RING := Color(0.3, 0.9, 0.4, 0.6)

@export var plane: Aircraft
## Optional. Its rings show while it is active.
@export var sky_path: SkyPath

## Runway ends in map pixels, for tests.
var runway := PackedVector2Array()

var _frame := Transform3D.IDENTITY
var _runway_length := 1000.0


## Where the runway is: frame's origin is its middle, -Z runs along it. Rebuilds the map.
func set_runway(frame: Transform3D, length: float) -> void:
	_frame = frame
	_runway_length = length
	_build_outline()


func _build_outline() -> void:
	var half := _runway_length / 2.0
	var ends := [_frame * Vector3(0, 0, half), _frame * Vector3(0, 0, -half)]
	var points: Array = ends.duplicate()
	if sky_path != null:
		for i in SkyPath.POINTS.size():
			points.append(_frame * SkyPath.POINTS[i])
	var low := Vector2(ends[0].x, ends[0].z)
	var high := low
	for p: Vector3 in points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	low -= Vector2.ONE * AROUND
	high += Vector2.ONE * AROUND
	var span := high - low
	_scale = (SIZE - 2.0 * PADDING) / maxf(span.x, span.y)
	_origin = Vector2(SIZE, SIZE) / 2.0 - (low + span / 2.0) * _scale
	runway = PackedVector2Array([to_map(ends[0]), to_map(ends[1])])


## Where the plane's arrow goes: its map spot, kept inside the box.
func arrow_spot(where: Vector3) -> Vector2:
	var edge := 12.0 * MARK
	return to_map(where).clamp(Vector2.ONE * edge, Vector2.ONE * (SIZE - edge))


func _draw_map() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), BACKGROUND)
	if runway.size() == 2:
		_canvas.draw_line(runway[0], runway[1], ROAD_EDGE, 12.0)
		_canvas.draw_line(runway[0], runway[1], ROAD, 7.0)
	if sky_path != null and sky_path.active:
		for i in SkyPath.POINTS.size():
			var p := to_map(sky_path.point(i))
			if i < sky_path.next:
				_canvas.draw_circle(p, 3.5 * MARK, DONE_RING)
			elif i == sky_path.next:
				_canvas.draw_circle(p, 7.0 * MARK, ROAD_EDGE)
				_canvas.draw_circle(p, 5.5 * MARK, NEXT_RING)
			else:
				_canvas.draw_arc(p, 4.0 * MARK, 0.0, TAU, 20, LATER_RING, 2.0, true)
	if plane != null:
		_draw_arrow(arrow_spot(plane.global_position), plane.global_basis.z)
