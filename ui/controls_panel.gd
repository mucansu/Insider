class_name ControlsPanel
extends CenterContainer
## US-031a (lobby v0, AC4): the pause menu's "Controls" sub-panel — 6 rows, keyboard | gamepad columns. Row names come from
## i18n/texts.csv; key names are read from the project's input map (UiInput key naming), so a rebinding shows up here too.
## No device detection (US-030 is in the pool). Opened from the pause menu's Controls button; Back / ui_cancel returns.

## "Back" was pressed (the pause menu returns to its card).
signal back_requested()

## Rows: text key + input actions (in display order; keyboard names joined with "/", duplicates dropped).
## `kbd_fallback` / stick text is used when the action has no key / is a stick axis.
const ROWS: Array[Dictionary] = [
	{"key": "CONTROLS_MOVE", "actions": [&"move_up", &"move_left", &"move_down", &"move_right"]},
	{"key": "CONTROLS_LOOK", "actions": [&"look_up", &"look_left", &"look_down", &"look_right"], "kbd_fallback": "CONTROLS_MOUSE"},
	{"key": "CONTROLS_SNEAK", "actions": [&"sneak"]},
	{"key": "CONTROLS_SPRINT", "actions": [&"sprint"]},
	{"key": "CONTROLS_INTERACT", "actions": [&"interact"]},
	{"key": "CONTROLS_SECONDARY", "actions": [&"intimidate"]},
]
## Trigger axis names (Xbox layout, same convention as UiInput.JOY_BUTTON_LABELS).
const JOY_TRIGGER_LABELS := {
	JOY_AXIS_TRIGGER_LEFT: "LT",
	JOY_AXIS_TRIGGER_RIGHT: "RT",
}

@onready var _grid: GridContainer = %Grid
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_build_rows()
	_back_button.pressed.connect(func() -> void: back_requested.emit())


## Focus target when the panel opens (gamepad / keyboard).
func focus_control() -> Control:
	return _back_button


## Keyboard column text of `actions`: first key of each action, "/"-joined, duplicates dropped; `fallback` key if none.
static func keyboard_text(actions: Array, fallback: String = "") -> String:
	var names: PackedStringArray = []
	for action: StringName in actions:
		if not InputMap.has_action(action):
			continue
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventKey:
				var name: String = UiInput._key_name(e as InputEventKey)
				if not names.has(name):
					names.append(name)
				break
	if names.is_empty():
		return TranslationServer.translate(fallback) if not fallback.is_empty() else ""
	return "/".join(names)


## Gamepad column text: a stick axis -> "Left/Right stick", a trigger -> LT/RT, else the first button's name.
static func gamepad_text(actions: Array) -> String:
	var names: PackedStringArray = []
	for action: StringName in actions:
		if not InputMap.has_action(action):
			continue
		var name: String = ""
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventJoypadMotion:
				name = _axis_name((e as InputEventJoypadMotion).axis)
				break
		if name.is_empty():
			for e: InputEvent in InputMap.action_get_events(action):
				if e is InputEventJoypadButton:
					var button: int = (e as InputEventJoypadButton).button_index
					name = UiInput.JOY_BUTTON_LABELS.get(button, str(button))
					break
		if not name.is_empty() and not names.has(name):
			names.append(name)
	return "/".join(names)


static func _axis_name(axis: JoyAxis) -> String:
	match axis:
		JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y:
			return TranslationServer.translate(&"CONTROLS_PAD_LSTICK")
		JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y:
			return TranslationServer.translate(&"CONTROLS_PAD_RSTICK")
	return JOY_TRIGGER_LABELS.get(axis, str(axis))


## Row labels in display order (tests): [name, keyboard, gamepad] per row.
func rows_text() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var cells: Array[Node] = _grid.get_children()
	for i: int in range(3, cells.size(), 3):  # skip the header row
		out.append(PackedStringArray([(cells[i] as Label).text, (cells[i + 1] as Label).text, (cells[i + 2] as Label).text]))
	return out


func _build_rows() -> void:
	_add_cell("", &"CaptionLabel")
	_add_cell(tr(&"CONTROLS_KEYBOARD"), &"CaptionLabel")
	_add_cell(tr(&"CONTROLS_GAMEPAD"), &"CaptionLabel")
	for row: Dictionary in ROWS:
		var actions: Array = row["actions"]
		_add_cell(tr(StringName(row["key"])), &"MutedLabel")
		_add_cell(keyboard_text(actions, str(row.get("kbd_fallback", ""))), &"")
		_add_cell(gamepad_text(actions), &"")


func _add_cell(text: String, variation: StringName) -> void:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.theme_type_variation = variation
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_grid.add_child(label)
