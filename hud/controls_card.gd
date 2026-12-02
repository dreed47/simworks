class_name ControlsCard
extends CanvasLayer
## The controller card. The track menu opens it when a race starts, and the car waits.
## X, H, or Esc opens it again. B, Enter, Esc, or a click closes it. The A button and
## Space do not, so starting does not pull the handbrake. While it shows, Y or Backspace
## goes back to the Drive or Fly screen.

const DESIGN := Vector2(1500, 780)
const DRIVE := Color(0.45, 0.78, 1.0)
const INK := Color(0.95, 0.95, 0.96)
const KEYS := Color(0.78, 0.8, 0.84)
const LINE := Color(0.55, 0.58, 0.62)
const PAD := Color(0.14, 0.14, 0.16)
const RIM := Color(0.9, 0.9, 0.92)

var _diagram: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build()
	if _starts_open():
		open()
	else:
		visible = false


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.84)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	_diagram = _make_diagram()
	_diagram.set_anchors_preset(Control.PRESET_FULL_RECT)
	_diagram.offset_bottom = -120.0
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_diagram)
	var hint := Label.new()
	hint.text = _hint_text()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -120.0
	hint.offset_bottom = -8.0
	hint.add_theme_font_size_override("font_size", 32)
	hint.add_theme_color_override("font_color", INK)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 8)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


## Open as soon as the game starts? The flying card answers for itself.
func _starts_open() -> bool:
	return Main.show_controls


func _make_diagram() -> Control:
	return Diagram.new()


func _hint_text() -> String:
	return "Press B or Enter to drive.   Y or Backspace: main menu.\nH, X, or Esc shows this again."


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	_diagram.queue_redraw()
	_hold_pause()


func close() -> void:
	visible = false
	_hold_pause()


## True for X, H, Esc, and the Menu button.
func wants_open(event: InputEvent) -> bool:
	return event.is_action_pressed("show_controls") or event.is_action_pressed("pause")


## True for B, Enter, Esc, X, H, Menu, and a click. Not the A button or Space.
## This project's ui_cancel is the Escape key only, so the B button is checked on its own.
func wants_close(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B:
		return true
	if event is InputEventKey and event.is_action_pressed("ui_accept") and not event.is_action_pressed("handbrake"):
		return true
	return wants_open(event) or event.is_action_pressed("ui_cancel")


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or _tuning_open():
		return
	if not is_open():
		if wants_open(event):
			open()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("main_menu"):
		get_viewport().set_input_as_handled()
		StartMenu.open_from(get_tree())
		return
	if wants_close(event):
		close()
	# Eat the press so Tab does not open the tuning panel under this card.
	get_viewport().set_input_as_handled()


func _tuning_open() -> bool:
	var tuning := get_parent().get_node_or_null("TuningPanel") if get_parent() != null else null
	return tuning != null and tuning.is_open()


func _hold_pause() -> void:
	var main := get_parent()
	if main != null and main.has_method("refresh_pause"):
		main.refresh_pause()
	else:
		get_tree().paused = is_open()


class Diagram extends Control:
	func _draw() -> void:
		var rect := size
		if rect.x < 200.0 or rect.y < 200.0:
			return
		var scale := minf(rect.x / ControlsCard.DESIGN.x, rect.y / ControlsCard.DESIGN.y)
		draw_set_transform((rect - ControlsCard.DESIGN * scale) * 0.5, 0.0, Vector2(scale, scale))
		var font := ThemeDB.fallback_font
		_draw_labels(font)
		_draw_pad(font)
		_draw_leaders(font)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


	func _draw_labels(font: Font) -> void:
		_pair(font, 580, 188, "Brake", "Left trigger · S or Down", true)
		_pair(font, 580, 250, "Shift down", "LB · Q · down past N is reverse", true)
		_pair(font, 580, 340, "Steer", "Left stick · A D or arrows", true)
		_text(font, Vector2(580, 430), "D-pad", 32, INK, true)
		_text(font, Vector2(580, 458), "Up Ghost · G", 22, KEYS, true)
		_text(font, Vector2(580, 484), "Down Mute · M", 22, KEYS, true)
		_text(font, Vector2(580, 510), "Left Map · N", 22, KEYS, true)
		_text(font, Vector2(580, 536), "Right AI car · I", 22, KEYS, true)
		_pair(font, 930, 188, "Gas", "Right trigger · W or Up", false)
		_pair(font, 930, 250, "Shift up", "RB · E", false)
		_text(font, Vector2(930, 330), "Reset", 32, DRIVE, false)
		_text(font, Vector2(930, 358), "Y · R", 22, KEYS, false)
		_text(font, Vector2(930, 384), "Tap: back on the road", 22, KEYS, false)
		_text(font, Vector2(930, 410), "Hold: the start", 22, KEYS, false)
		_pair(font, 930, 470, "Handbrake", "A · Space", false)
		_pair(font, 930, 540, "Controls", "X button · H", false)
		_text(font, Vector2(660, 650), "Tuning", 32, INK, true)
		_text(font, Vector2(660, 678), "View · Tab", 22, KEYS, true)
		_text(font, Vector2(860, 650), "Pause", 32, INK, false)
		_text(font, Vector2(860, 678), "Menu · Esc", 22, KEYS, false)
		_center(font, Vector2(750, 724), "On Clarion and Watkins Glen, tap Y for the road. Hold Y for the start.", 20, KEYS)


	func _pair(font: Font, x: float, y: float, title: String, keys: String, right: bool) -> void:
		_text(font, Vector2(x, y), title, 32, DRIVE if _drives(title) else INK, right)
		_text(font, Vector2(x, y + 28), keys, 22, KEYS, right)


	func _drives(title: String) -> bool:
		return title in ["Brake", "Shift down", "Steer", "Gas", "Shift up", "Reset", "Handbrake"]


	func _center(font: Font, at: Vector2, text: String, size: int, color: Color) -> void:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_text(font, Vector2(at.x + width * 0.5, at.y), text, size, color, true)


	func _text(font: Font, at: Vector2, text: String, size: int, color: Color, right: bool) -> void:
		if text.is_empty():
			return
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := at
		if right:
			pos.x -= width
		for nudge in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_string(font, pos + nudge, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


	func _draw_pad(font: Font) -> void:
		var body := PackedVector2Array([
			Vector2(750, 230), Vector2(690, 222), Vector2(640, 245), Vector2(625, 310),
			Vector2(615, 400), Vector2(645, 490), Vector2(690, 555), Vector2(730, 500),
			Vector2(748, 460), Vector2(762, 460), Vector2(800, 500), Vector2(840, 555),
			Vector2(885, 490), Vector2(910, 400), Vector2(900, 310), Vector2(885, 245),
			Vector2(830, 222),
		])
		draw_colored_polygon(body, PAD)
		var outline := body.duplicate()
		outline.append(body[0])
		draw_polyline(outline, RIM, 3.0, true)
		_trap(PackedVector2Array([Vector2(635, 165), Vector2(720, 165), Vector2(708, 205), Vector2(648, 205)]), "LT")
		_trap(PackedVector2Array([Vector2(790, 165), Vector2(875, 165), Vector2(862, 205), Vector2(803, 205)]), "RT")
		_pill(Rect2(640, 212, 78, 24), "LB", font)
		_pill(Rect2(812, 212, 78, 24), "RB", font)
		_stick(Vector2(705, 330), true)
		_stick(Vector2(820, 490), _right_stick_used())
		draw_rect(Rect2(698, 400, 18, 58), PAD)
		draw_rect(Rect2(678, 420, 58, 18), PAD)
		draw_rect(Rect2(698, 400, 18, 58), RIM, false, 2.0)
		draw_rect(Rect2(678, 420, 58, 18), RIM, false, 2.0)
		_face(font, Vector2(835, 292), "Y", Color(0.95, 0.72, 0.12), Color(0.1, 0.08, 0.02))
		_face(font, Vector2(835, 388), "A", Color(0.15, 0.62, 0.28), INK)
		_face(font, Vector2(787, 340), "X", Color(0.2, 0.45, 0.95), INK)
		_face(font, Vector2(883, 340), "B", Color(0.85, 0.16, 0.14), INK)
		draw_circle(Vector2(748, 360), 8, PAD)
		draw_arc(Vector2(748, 360), 8, 0, TAU, 24, RIM, 2.0, true)
		draw_circle(Vector2(788, 360), 8, PAD)
		draw_arc(Vector2(788, 360), 8, 0, TAU, 24, RIM, 2.0, true)
		draw_circle(Vector2(768, 325), 12, PAD)
		draw_arc(Vector2(768, 325), 12, 0, TAU, 24, RIM, 2.0, true)


	func _right_stick_used() -> bool:
		return false


	## Lines from the buttons to their labels, and the note under the card.
	func _draw_leaders(font: Font) -> void:
		draw_line(Vector2(720, 178), Vector2(600, 178), LINE, 2.0)
		draw_line(Vector2(640, 224), Vector2(600, 240), LINE, 2.0)
		draw_line(Vector2(677, 330), Vector2(600, 330), LINE, 2.0)
		draw_line(Vector2(678, 429), Vector2(600, 450), LINE, 2.0)
		draw_line(Vector2(875, 178), Vector2(920, 178), LINE, 2.0)
		draw_line(Vector2(890, 224), Vector2(920, 240), LINE, 2.0)
		draw_line(Vector2(851, 292), Vector2(920, 320), LINE, 2.0)
		draw_line(Vector2(851, 388), Vector2(920, 460), LINE, 2.0)
		draw_line(Vector2(748, 368), Vector2(748, 620), LINE, 2.0)
		draw_line(Vector2(748, 620), Vector2(660, 640), LINE, 2.0)
		draw_line(Vector2(788, 368), Vector2(788, 620), LINE, 2.0)
		draw_line(Vector2(788, 620), Vector2(900, 640), LINE, 2.0)
		_center(font, Vector2(750, 754), "Right stick does nothing. L is the road guide. F3 is the text numbers.", 20, KEYS)


	func _trap(points: PackedVector2Array, name: String) -> void:
		draw_colored_polygon(points, PAD)
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, RIM, 2.5, true)
		var mid := (points[0] + points[2]) * 0.5
		_text(ThemeDB.fallback_font, mid + Vector2(12, 6), name, 16, INK, true)


	func _pill(rect: Rect2, name: String, font: Font) -> void:
		draw_rect(rect, PAD)
		draw_rect(rect, RIM, false, 2.0)
		_text(font, rect.get_center() + Vector2(10, 6), name, 16, INK, true)


	func _stick(center: Vector2, steer: bool) -> void:
		draw_circle(center, 28, PAD)
		draw_arc(center, 28, 0, TAU, 40, RIM, 2.5, true)
		draw_circle(center, 10, RIM if steer else KEYS)
		if steer:
			draw_line(center + Vector2(-18, 0), center + Vector2(-8, 0), DRIVE, 4.0)
			draw_line(center + Vector2(8, 0), center + Vector2(18, 0), DRIVE, 4.0)


	func _face(font: Font, center: Vector2, letter: String, fill: Color, ink: Color) -> void:
		draw_circle(center, 18, fill)
		draw_arc(center, 18, 0, TAU, 32, RIM, 2.0, true)
		_text(font, center + Vector2(8, 6), letter, 20, ink, true)
