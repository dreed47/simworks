class_name FlightControlsCard
extends ControlsCard
## The controller card for flying. Opens when a flight starts from the Fly screen, and the
## plane waits. H or the X button opens it again. B, Enter, Esc, H, X or a click closes it.
## Esc does not open it: Esc is the pause screen here. Y or Backspace goes back to the menu.


func _starts_open() -> bool:
	return FlightMain.show_controls


func _make_diagram() -> Control:
	return FlightDiagram.new()


func _hint_text() -> String:
	return "Press B or Enter to fly.   Y or Backspace: main menu.\nH or X shows this again."


## H and the X button only. Esc and Menu open the pause screen instead.
func wants_open(event: InputEvent) -> bool:
	return event.is_action_pressed("show_controls")


## Stays out of the way while the pause screen is up.
func _tuning_open() -> bool:
	var pause := get_parent().get_node_or_null("FlightPause") if get_parent() != null else null
	return pause != null and pause.is_open()


class FlightDiagram extends ControlsCard.Diagram:
	func _draw_labels(font: Font) -> void:
		_pair(font, 580, 188, "Throttle down", "Left trigger · S", true)
		_pair(font, 580, 340, "Pitch and roll", "Left stick · arrow keys", true)
		_text(font, Vector2(580, 430), "D-pad", 32, INK, true)
		_text(font, Vector2(580, 458), "Up Sky rings · L", 22, KEYS, true)
		_text(font, Vector2(580, 484), "Down Mute · M", 22, KEYS, true)
		_text(font, Vector2(580, 510), "Left Map · N", 22, KEYS, true)
		_text(font, Vector2(580, 536), "Right View · C", 22, KEYS, true)
		_pair(font, 930, 188, "Throttle up", "Right trigger · W", false)
		_pair(font, 930, 290, "Reset", "Y · R  (back on the runway)", false)
		_pair(font, 930, 390, "Brakes", "A · Space  (on the ground)", false)
		_pair(font, 930, 480, "Rudder", "Right stick · A D", false)
		_pair(font, 930, 570, "Controls", "X button · H", false)
		_pair(font, 580, 620, "Autopilot", "B · P  (holds height)", true)
		_text(font, Vector2(860, 650), "Pause", 32, INK, false)
		_text(font, Vector2(860, 678), "Menu · Esc", 22, KEYS, false)
		_center(font, Vector2(750, 724), "Push the stick forward (or Up arrow) to point the nose down. Pull back to climb.", 20, KEYS)


	func _drives(title: String) -> bool:
		return title in ["Throttle down", "Pitch and roll", "Throttle up", "Reset", "Brakes", "Rudder"]


	func _right_stick_used() -> bool:
		return true


	func _draw_leaders(font: Font) -> void:
		draw_line(Vector2(720, 178), Vector2(600, 178), LINE, 2.0)
		draw_line(Vector2(677, 330), Vector2(600, 330), LINE, 2.0)
		draw_line(Vector2(678, 429), Vector2(600, 450), LINE, 2.0)
		draw_line(Vector2(875, 178), Vector2(920, 178), LINE, 2.0)
		draw_line(Vector2(851, 292), Vector2(920, 282), LINE, 2.0)
		draw_line(Vector2(851, 388), Vector2(920, 382), LINE, 2.0)
		draw_line(Vector2(848, 490), Vector2(920, 472), LINE, 2.0)
		draw_line(Vector2(788, 368), Vector2(788, 620), LINE, 2.0)
		draw_line(Vector2(788, 620), Vector2(900, 640), LINE, 2.0)
		_center(font, Vector2(750, 754), "F3 hides the numbers. Pause to change the help level.", 20, KEYS)
