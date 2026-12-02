extends Node2D
## Throw aim visual (US-056; visual only, KR-003): local player only. Reads `Status/Throw` (PlayerThrow): while aiming, a dashed arc
## from the player to the landing point (ThrowRules.arc_point; the dashes crawl toward the target, static under
## GameSettings.reduced_motion) and a landing ring (warning colour when a wall cut the arc); while a throwable product is in the hand and
## not aiming, the hint line "[Sağ tık] Fırlat" (tr key HINT_THROW) under the player. Tone colours only (S9).

const SAMPLES := 28
const DASH_WIDTH := 2.0
const RING_RADIUS := 10.0
const DASH_SPEED := 3.0
const HINT_KEY := "HINT_THROW"
const HINT_OFFSET := Vector2(0.0, 30.0)
const HINT_SIZE := 11

var _player: Node2D = null
var _throw: PlayerThrow = null
var _phase: float = 0.0
var _hint: Label = null


func _ready() -> void:
	_player = get_parent().get_parent() as Node2D if get_parent() != null else null
	_throw = _player.get_node_or_null(^"Status/Throw") as PlayerThrow if _player != null else null
	z_index = 30
	if _throw == null:
		set_process(false)
		return
	_hint = Label.new()
	_hint.name = "ThrowHint"
	_hint.text = HINT_KEY
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override(&"font_size", HINT_SIZE)
	_hint.add_theme_color_override(&"font_color", ThemeTokens.tone().fg_color)
	_hint.add_theme_color_override(&"font_outline_color", ThemeTokens.tone().bg_color)
	_hint.add_theme_constant_override(&"outline_size", 3)
	_hint.size = Vector2(120.0, 16.0)
	_hint.position = HINT_OFFSET - Vector2(60.0, 0.0)
	_hint.visible = false
	add_child(_hint)


func _local() -> bool:
	return _player != null and _player.has_method(&"is_local") and bool(_player.call(&"is_local"))


func _process(delta: float) -> void:
	var local: bool = _local()
	_hint.visible = local and _throw.can_throw() and not _throw.aiming
	if not GameSettings.reduced_motion():
		_phase = fmod(_phase + delta * DASH_SPEED, 2.0)
	queue_redraw()


func _draw() -> void:
	if _throw == null or not _local() or not _throw.aiming or not _throw.aim_target.is_finite():
		return
	var tone: Tone = ThemeTokens.tone()
	var t: ThrowTuning = _throw.tuning
	var from: Vector2 = to_local(_throw.aim_from)
	var to: Vector2 = to_local(_throw.aim_target)
	var peak: float = ThrowRules.arc_peak(from.distance_to(to), t.max_range, t.arc_peak_px)
	var color: Color = Color(tone.fg_color, 0.85)
	var prev: Vector2 = from
	for i: int in range(1, SAMPLES + 1):
		var k: float = float(i) / float(SAMPLES)
		var point: Vector2 = ThrowRules.arc_point(from, to, k, peak)
		if int(floor(float(i) - _phase)) % 2 == 0:
			draw_line(prev, point, color, DASH_WIDTH, true)
		prev = point
	var ring: Color = tone.accent_color if _throw.aim_clipped else tone.fg_color
	draw_arc(to, RING_RADIUS, 0.0, TAU, 24, ring, 2.0, true)
	draw_circle(to, 2.0, ring)
