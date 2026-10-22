class_name SettingsMenu
extends Control
## Settings screen v0 (US-025, UX-4): audio buses, window mode, VSync, FPS cap, reduced motion, font scale, hints.
## Same scene opened from the main menu and the pause menu (overlay); every change goes to GameSettings at once (applied + saved).
## Keyboard/gamepad: vertical focus chain + Tab ring over every control and Back; Esc / gamepad B (ui_cancel) or pause closes.
## On close `closed` is emitted; the opener returns focus to its own Settings button.

## The screen was closed.
signal closed()

## Bus -> label key.
const BUS_KEYS := {&"Master": "SETTINGS_BUS_MASTER", &"Music": "SETTINGS_BUS_MUSIC", &"SFX": "SETTINGS_BUS_SFX",
	&"Ambience": "SETTINGS_BUS_AMBIENCE"}
## Slider step (percent).
const VOLUME_STEP := 5.0
## Vertical room kept free around the card (title + Back + margins) when fitting the scroll area.
const SCREEN_RESERVE_PX := 120.0

@onready var _card: Control = %Card
@onready var _scroll: ScrollContainer = %Scroll
@onready var _rows: VBoxContainer = %Rows
@onready var _back_button: Button = %BackButton

var _volume_sliders: Dictionary = {}  # bus -> HSlider
var _volume_values: Dictionary = {}  # bus -> Label
var _window_option: OptionButton = null
var _vsync_check: CheckButton = null
var _fps_option: OptionButton = null
var _low_gfx_check: CheckButton = null
var _motion_check: CheckButton = null
var _font_option: OptionButton = null
var _hints_check: CheckButton = null
var _focus_order: Array[Control] = []


func _ready() -> void:
	ThemeTokens.apply(self)
	_build_rows()
	_back_button.pressed.connect(close)
	_setup_focus()
	hide()
	UiInput.block_gameplay_while_visible(self)


func open() -> void:
	# Embedded in a screen (main/pause menu) that wired every button under it to its own UI player; standalone: own player.
	if UiSfx.find_for(self) == null:
		UiSfx.wire_buttons(self)
	refresh()
	show()
	_fit()
	_focus_order[0].grab_focus()


func close() -> void:
	if not visible:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


## Controls in focus order (tests walk them like a gamepad would).
func focus_controls() -> Array[Control]:
	return _focus_order


func volume_slider(bus: StringName) -> HSlider:
	return _volume_sliders.get(bus) as HSlider


func window_option() -> OptionButton:
	return _window_option


func vsync_check() -> CheckButton:
	return _vsync_check


func fps_option() -> OptionButton:
	return _fps_option


func low_gfx_check() -> CheckButton:
	return _low_gfx_check


func motion_check() -> CheckButton:
	return _motion_check


func font_option() -> OptionButton:
	return _font_option


func hints_check() -> CheckButton:
	return _hints_check


## Controls show the stored values (signals are not fired).
func refresh() -> void:
	_fill_option_texts()
	for bus: StringName in _volume_sliders:
		var slider: HSlider = _volume_sliders[bus]
		slider.set_value_no_signal(roundf(GameSettings.bus_volume(bus) * 100.0))
		_show_percent(bus, slider.value)
	_window_option.select(_window_option.get_item_index(int(GameSettings.get_value(GameSettings.KEY_WINDOW_MODE))))
	_vsync_check.set_pressed_no_signal(bool(GameSettings.get_value(GameSettings.KEY_VSYNC)))
	_fps_option.select(GameSettings.FPS_CHOICES.find(int(GameSettings.get_value(GameSettings.KEY_MAX_FPS))))
	_low_gfx_check.set_pressed_no_signal(GameSettings.low_gfx())
	_motion_check.set_pressed_no_signal(GameSettings.reduced_motion())
	_font_option.select(GameSettings.FONT_SCALES.find(GameSettings.font_scale()))
	_hints_check.set_pressed_no_signal(GameSettings.hints_enabled())


func _unhandled_input(event: InputEvent) -> void:
	if visible and UiInput.is_pause_close_event(event):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		_fit()


## Scroll area height = content, capped by the viewport (no overflow at 720p with a 150% font scale).
func _fit() -> void:
	var wanted: float = _rows.get_combined_minimum_size().y
	var room: float = get_viewport_rect().size.y - SCREEN_RESERVE_PX - _back_button.get_combined_minimum_size().y * 2.0
	var height: float = clampf(wanted, 0.0, maxf(room, 0.0))
	if not is_equal_approx(_scroll.custom_minimum_size.y, height):
		_scroll.custom_minimum_size.y = height
	_card.reset_size()


# --- build ---

func _build_rows() -> void:
	var audio: GridContainer = _section("SETTINGS_SECTION_AUDIO")
	for bus: StringName in GameSettings.audio_buses():
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = VOLUME_STEP
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		var value_label := Label.new()
		value_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		value_label.theme_type_variation = &"MutedLabel"
		value_label.custom_minimum_size.x = 56.0
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var box := HBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(slider)
		box.add_child(value_label)
		_row(audio, str(BUS_KEYS.get(bus, "SETTINGS_BUS_MASTER")), box, slider)
		_volume_sliders[bus] = slider
		_volume_values[bus] = value_label
	var display: GridContainer = _section("SETTINGS_SECTION_DISPLAY")
	_window_option = OptionButton.new()
	_window_option.add_item("SETTINGS_WINDOWED", GameSettings.WINDOWED)
	_window_option.add_item("SETTINGS_FULLSCREEN", GameSettings.FULLSCREEN)
	_window_option.item_selected.connect(func(i: int) -> void:
		GameSettings.set_value(GameSettings.KEY_WINDOW_MODE, _window_option.get_item_id(i)))
	_row(display, "SETTINGS_WINDOW_MODE", _window_option)
	_vsync_check = _check(GameSettings.KEY_VSYNC)
	_row(display, "SETTINGS_VSYNC", _vsync_check)
	_fps_option = OptionButton.new()
	_fps_option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # numeric items; texts set in _fill_option_texts
	for _fps: int in GameSettings.FPS_CHOICES:
		_fps_option.add_item("")
	_fps_option.item_selected.connect(func(i: int) -> void:
		GameSettings.set_value(GameSettings.KEY_MAX_FPS, GameSettings.FPS_CHOICES[i]))
	_row(display, "SETTINGS_MAX_FPS", _fps_option)
	_low_gfx_check = _check(GameSettings.KEY_LOW_GFX)
	_row(display, "SETTINGS_LOW_GFX", _low_gfx_check)
	_note(display, "SETTINGS_LOW_GFX_NOTE")
	var access: GridContainer = _section("SETTINGS_SECTION_ACCESS")
	_motion_check = _check(GameSettings.KEY_REDUCE_MOTION)
	_row(access, "SETTINGS_REDUCE_MOTION", _motion_check)
	_note(access, "SETTINGS_REDUCE_MOTION_NOTE")
	_font_option = OptionButton.new()
	_font_option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for _scale: float in GameSettings.FONT_SCALES:
		_font_option.add_item("")
	_fill_option_texts()
	_font_option.item_selected.connect(func(i: int) -> void:
		GameSettings.set_value(GameSettings.KEY_FONT_SCALE, GameSettings.FONT_SCALES[i]))
	_row(access, "SETTINGS_FONT_SCALE", _font_option)
	_note(access, "SETTINGS_FONT_SCALE_NOTE")
	_hints_check = _check(GameSettings.KEY_HINTS)
	_row(access, "SETTINGS_HINTS", _hints_check)


## Numeric option texts (translated here; these option buttons do not auto-translate).
func _fill_option_texts() -> void:
	for i: int in GameSettings.FPS_CHOICES.size():
		var fps: int = GameSettings.FPS_CHOICES[i]
		_fps_option.set_item_text(i, tr(&"SETTINGS_FPS_UNLIMITED") if fps == 0 else tr(&"SETTINGS_FPS_VALUE") % fps)
	for i: int in GameSettings.FONT_SCALES.size():
		_font_option.set_item_text(i, tr(&"SETTINGS_PERCENT") % roundi(GameSettings.FONT_SCALES[i] * 100.0))


func _section(title_key: String) -> GridContainer:
	var heading := Label.new()
	heading.text = title_key
	heading.theme_type_variation = &"CaptionLabel"
	_rows.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_child(grid)
	return grid


## Muted, wrapping one-line note under the previous row (control column).
func _note(grid: GridContainer, text_key: String) -> void:
	var note := Label.new()
	note.text = text_key
	note.theme_type_variation = &"MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 1.0
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(Control.new())
	grid.add_child(note)


## Label + control row; `focus` is the focusable control (defaults to `control`).
func _row(grid: GridContainer, label_key: String, control: Control, focus: Control = null) -> void:
	var label := Label.new()
	label.text = label_key
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)
	var target: Control = focus if focus != null else control
	target.focus_mode = Control.FOCUS_ALL
	_focus_order.append(target)


func _check(key: String) -> CheckButton:
	var check := CheckButton.new()
	check.toggled.connect(func(on: bool) -> void: GameSettings.set_value(key, on))
	return check


func _on_volume_changed(value: float, bus: StringName) -> void:
	GameSettings.set_value(GameSettings.audio_key(bus), value / 100.0)
	_show_percent(bus, value)


func _show_percent(bus: StringName, value: float) -> void:
	(_volume_values[bus] as Label).text = tr(&"SETTINGS_PERCENT") % roundi(value)


## Vertical chain + Tab ring: every row control, then Back.
func _setup_focus() -> void:
	_focus_order.append(_back_button)
	UiInput.vertical(_focus_order)
	UiInput.tab_ring(_focus_order)
