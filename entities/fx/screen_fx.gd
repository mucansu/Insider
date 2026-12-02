class_name ScreenFx
extends CanvasLayer
## US-057: one-place screen effects hook. Static API (any package may call): `ScreenFx.shake(strength_px, sec)` shakes the GAME camera
## (Camera2D offset, not the security camera), `ScreenFx.flash(color, sec)` fades a full-screen tint. Also listens to
## `Game.alert_level_changed`: rising tier = short shake (0.25 s) + red flash; tier >= 2 a red edge vignette pulse (slow at 2,
## marked at 3). reduced_motion: no shake, no flash, vignette steady and faint. Created lazily (`ScreenFx.ensure()`), lives under root.

const GROUP := &"screen_fx"
const LAYER := 4
const SHAKE_ON_RISE := 5.0
const SHAKE_SEC := 0.25
const FLASH_ON_RISE := Color(0.85, 0.12, 0.10, 0.22)
const VIGNETTE_COLOR := Color(0.85, 0.10, 0.08)

var _rect_flash: ColorRect
var _vignette: TextureRect
var _flash_t: float = 0.0
var _flash_len: float = 0.0
var _flash_color: Color = Color(0, 0, 0, 0)
var _shake_t: float = 0.0
var _shake_len: float = 0.0
var _shake_amp: float = 0.0
var _cam: Camera2D = null
var _tier: int = 0
var _clock: float = 0.0


static func ensure() -> ScreenFx:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var existing: Node = tree.get_first_node_in_group(GROUP)
	if existing != null:
		return existing as ScreenFx
	var fx: ScreenFx = ScreenFx.new()
	fx.name = "ScreenFx"
	tree.root.add_child.call_deferred(fx)
	return fx


static func shake(strength: float, sec: float) -> void:
	var fx: ScreenFx = ensure()
	if fx != null:
		fx.start_shake(strength, sec)


static func flash(color: Color, sec: float) -> void:
	var fx: ScreenFx = ensure()
	if fx != null:
		fx.start_flash(color, sec)


func _ready() -> void:
	layer = LAYER
	add_to_group(GROUP)
	_vignette = TextureRect.new()
	_vignette.texture = _vignette_texture()
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	add_child(_vignette)
	_rect_flash = ColorRect.new()
	_rect_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect_flash.color = Color(0, 0, 0, 0)
	add_child(_rect_flash)
	var game: Node = get_node_or_null("/root/Game")
	if game != null and game.has_signal(&"alert_level_changed"):
		game.connect(&"alert_level_changed", _on_alert)
		if game.has_method(&"alert_level"):
			_tier = int(game.call(&"alert_level"))


static func _vignette_texture() -> GradientTexture2D:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(VIGNETTE_COLOR, 0.0), Color(VIGNETTE_COLOR, 0.0), Color(VIGNETTE_COLOR, 0.9)])
	var t: GradientTexture2D = GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.15, 0.5)
	t.width = 256
	t.height = 256
	return t


func start_shake(strength: float, sec: float) -> void:
	if GameSettings.reduced_motion() or strength <= 0.0 or sec <= 0.0:
		return
	_shake_amp = maxf(strength, _shake_amp if _shake_t > 0.0 else 0.0)
	_shake_len = sec
	_shake_t = sec


func start_flash(color: Color, sec: float) -> void:
	if GameSettings.reduced_motion() or sec <= 0.0:
		return
	_flash_color = color
	_flash_len = sec
	_flash_t = sec


func tier() -> int:
	return _tier


## Vignette alpha for the current tier and clock (pure; tests).
static func vignette_alpha(tier_value: int, clock: float, reduced: bool) -> float:
	if tier_value < 2:
		return 0.0
	if reduced:
		return 0.12 if tier_value == 2 else 0.22
	if tier_value == 2:
		return 0.22 + 0.14 * (0.5 + 0.5 * sin(clock * TAU / 2.6))
	return 0.45 + 0.35 * (0.5 + 0.5 * sin(clock * TAU / 0.9))


func _on_alert(level: int) -> void:
	var rose: bool = level > _tier
	_tier = level
	if rose and level >= 1:
		start_shake(SHAKE_ON_RISE + float(level), SHAKE_SEC)
		start_flash(FLASH_ON_RISE, 0.35)


func _process(delta: float) -> void:
	_clock += delta
	_vignette.modulate.a = move_toward(_vignette.modulate.a, vignette_alpha(_tier, _clock, GameSettings.reduced_motion()), delta * 3.0)
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - delta)
		var c: Color = _flash_color
		c.a *= _flash_t / _flash_len
		_rect_flash.color = c
	elif _rect_flash.color.a > 0.0:
		_rect_flash.color = Color(0, 0, 0, 0)
	if _shake_t > 0.0:
		_shake_t = maxf(0.0, _shake_t - delta)
		var cam: Camera2D = get_viewport().get_camera_2d()
		if cam != _cam and is_instance_valid(_cam):
			_cam.offset = Vector2.ZERO
		_cam = cam
		if cam != null:
			var k: float = _shake_t / _shake_len
			cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_amp * k
		if _shake_t <= 0.0:
			_shake_amp = 0.0
			if is_instance_valid(_cam):
				_cam.offset = Vector2.ZERO
