class_name GameSettings
extends RefCounted
## Player settings v0 (US-025, UX-4): single in-memory store with static members (no autoload), persisted to `user://settings.cfg`
## (ConfigFile). Every `set_value` applies the setting at once (audio buses, window, VSync, FPS cap, theme font scale) and saves.
## main.gd loads + applies at startup (`load_and_apply`); the settings screen (ui/settings_menu.gd) writes through `set_value`.
## Reduced motion has one source: `reduced_motion()`; puppet, NPC visual/sight gate, fog, noise ring, escape marker, bag and HUD
## pops read it (their own `reduce_motion` flags stay as test/local overrides OR-ed with this).
## Low graphics (IS-075) has one source here too: applied with FogLayer.set_lite; main.gd applies --low-gfx first, a stored value wins.
## Host game rules (vision mode, ...) are NOT here (lobby, US-031).

const PATH := "user://settings.cfg"

const KEY_REDUCE_MOTION := "access/reduce_motion"
const KEY_FONT_SCALE := "access/font_scale"
const KEY_HINTS := "access/hints"
const KEY_WINDOW_MODE := "display/window_mode"
const KEY_VSYNC := "display/vsync"
const KEY_MAX_FPS := "display/max_fps"
const KEY_LOW_GFX := "display/low_gfx"
const AUDIO_PREFIX := "audio/"

## Audio buses offered (default_bus_layout.tres; at most 4): Master + music/sfx/ambience. A missing bus is skipped.
const AUDIO_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX", &"Ambience"]
## Window modes (option id = value).
const WINDOWED := 0
const FULLSCREEN := 1
## FPS cap choices (0 = unlimited).
const FPS_CHOICES: Array[int] = [30, 60, 120, 144, 0]
## Font scale levels (theme font sizes are multiplied). v0: 100% / 125% (Fable, US-025 review).
const FONT_SCALES: Array[float] = [1.0, 1.25]

## File in use; tests point it at a temporary file.
static var file_path: String = PATH
## Whether display settings (window mode, VSync) are pushed to the DisplayServer; off for headless/automation (screenshot harness
## sizes its own window).
static var display_enabled: bool = true
static var _values: Dictionary = defaults()
## IS-075 low graphics: the stored value wins only if the player chose it (file has it / set_value); otherwise the --low-gfx
## flag (or the full default) already applied by main.gd stays and is not written to the file.
static var _low_gfx_explicit: bool = false


static func defaults() -> Dictionary:
	var d: Dictionary = {
		KEY_REDUCE_MOTION: false,
		KEY_FONT_SCALE: 1.0,
		KEY_HINTS: true,
		KEY_WINDOW_MODE: WINDOWED,
		KEY_VSYNC: true,
		KEY_MAX_FPS: 0,
		KEY_LOW_GFX: false,
	}
	for bus: StringName in AUDIO_BUSES:
		d[audio_key(bus)] = 1.0
	return d


static func audio_key(bus: StringName) -> String:
	return AUDIO_PREFIX + String(bus)


## Buses of AUDIO_BUSES that exist in the active layout.
static func audio_buses() -> Array[StringName]:
	var out: Array[StringName] = []
	for bus: StringName in AUDIO_BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			out.append(bus)
	return out


static func get_value(key: String) -> Variant:
	return _values.get(key, defaults().get(key))


## Sets, applies at once and (with `persist`) writes the file. An unknown key is ignored with a warning.
static func set_value(key: String, value: Variant, persist: bool = true) -> void:
	if not defaults().has(key):
		push_warning("GameSettings: bilinmeyen ayar: " + key)
		return
	_values[key] = _sanitize(key, value)
	if key == KEY_LOW_GFX:
		_low_gfx_explicit = true
	_apply_key(key)
	if persist:
		save()


# --- typed readers (single source for consumers) ---

static func reduced_motion() -> bool:
	return bool(get_value(KEY_REDUCE_MOTION))


## Sets reduced motion for this run without saving (Puppet.set_reduced_motion API, tests).
static func reduced_motion_override(on: bool) -> void:
	set_value(KEY_REDUCE_MOTION, on, false)


static func hints_enabled() -> bool:
	return bool(get_value(KEY_HINTS))


static func font_scale() -> float:
	return float(get_value(KEY_FONT_SCALE))


static func bus_volume(bus: StringName) -> float:
	return float(get_value(audio_key(bus)))


## IS-075: lite vision-fog shader chosen (Display › Low graphics).
static func low_gfx() -> bool:
	return bool(get_value(KEY_LOW_GFX))


# --- persistence ---

static func save() -> Error:
	var cfg := ConfigFile.new()
	for key: String in _values:
		if key == KEY_LOW_GFX and not _low_gfx_explicit:
			continue  # the --low-gfx flag state is not the player's choice
		var parts: PackedStringArray = key.split("/", true, 1)
		cfg.set_value(parts[0], parts[1], _values[key])
	var err: Error = cfg.save(file_path)
	if err != OK:
		push_warning("GameSettings: %s yazılamadı (%s)" % [file_path, error_string(err)])
	return err


## Reads the file (missing/corrupt -> defaults; unknown keys and bad types are ignored), then applies everything.
static func load_and_apply() -> void:
	_values = defaults()
	_low_gfx_explicit = false
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(file_path) and cfg.load(file_path) == OK:
		for key: String in _values:
			var parts: PackedStringArray = key.split("/", true, 1)
			if cfg.has_section_key(parts[0], parts[1]):
				var v: Variant = cfg.get_value(parts[0], parts[1])
				if typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
					_values[key] = _sanitize(key, v)
					if key == KEY_LOW_GFX:
						_low_gfx_explicit = true
	if not _low_gfx_explicit:
		_values[KEY_LOW_GFX] = FogLayer.lite_enabled()  # keep what --low-gfx / the default set
	apply_all()


## Back to defaults in memory (no save) and applies them; tests call this to leave no state behind.
static func reset_to_defaults() -> void:
	_values = defaults()
	_low_gfx_explicit = false
	apply_all()


static func apply_all() -> void:
	for key: String in _values:
		_apply_key(key)


# --- apply ---

static func _sanitize(key: String, value: Variant) -> Variant:
	match key:
		KEY_REDUCE_MOTION, KEY_HINTS, KEY_VSYNC, KEY_LOW_GFX:
			return bool(value)
		KEY_WINDOW_MODE:
			return FULLSCREEN if int(value) == FULLSCREEN else WINDOWED
		KEY_MAX_FPS:
			var fps: int = int(value)
			return fps if fps in FPS_CHOICES else 0
		KEY_FONT_SCALE:
			var best: float = FONT_SCALES[0]
			for s: float in FONT_SCALES:
				if absf(s - float(value)) < absf(best - float(value)):
					best = s
			return best
	return clampf(float(value), 0.0, 1.0)  # audio


static func _apply_key(key: String) -> void:
	var value: Variant = _values[key]
	if key.begins_with(AUDIO_PREFIX):
		var index: int = AudioServer.get_bus_index(StringName(key.trim_prefix(AUDIO_PREFIX)))
		if index >= 0:
			var linear: float = float(value)
			AudioServer.set_bus_mute(index, linear <= 0.0)
			AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
		return
	match key:
		KEY_FONT_SCALE:
			ThemeTokens.set_font_scale(float(value))
		KEY_MAX_FPS:
			Engine.max_fps = int(value)
		KEY_LOW_GFX:
			FogLayer.set_lite(bool(value))
		KEY_WINDOW_MODE:
			if _display_live():
				var fullscreen: bool = int(value) == FULLSCREEN
				var current: DisplayServer.WindowMode = DisplayServer.window_get_mode()
				var is_full: bool = current == DisplayServer.WINDOW_MODE_FULLSCREEN \
						or current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
				if fullscreen != is_full:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen
							else DisplayServer.WINDOW_MODE_WINDOWED)
		KEY_VSYNC:
			if _display_live():
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(value)
						else DisplayServer.VSYNC_DISABLED)


static func _display_live() -> bool:
	return display_enabled and DisplayServer.get_name() != "headless"
