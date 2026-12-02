class_name ThrownBottle
extends Node2D
## Flying bottle visual (US-056; visual only, KR-003): created on every peer by PlayerThrow's flight event, added to the level. Moves
## along from->to in `seconds`; the shadow stays on the ground, the bottle rises on the arc (ThrowRules.arc_point) and grows with the
## height (height feel). On arrival: glass shard burst (CPUParticles2D, fewer under GameSettings.reduced_motion), "glass_break" sound
## (SfxEmitter) and a short shard stain, then frees itself. The noise ring and the NPC reaction come from the host (NoiseBus); this node
## carries no rule.

const SHADOW_RADIUS := Vector2(6.0, 2.5)
const SPIN_RAD_PER_SEC := 14.0
const GROW_PER_PX := 0.012
const SHARDS := 26
const SHARDS_REDUCED := 6
const LINGER_SEC := 1.6
const SOUND := &"glass_break"

## Reduced motion for tests (also GameSettings.reduced_motion()).
static var reduced_motion: bool = false

var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO
var seconds: float = 0.5
var peak: float = 0.0
var product: StringName = &""

var _t: float = 0.0
var _broken: bool = false
var _linger: float = 0.0


func setup(start: Vector2, end: Vector2, flight_sec: float, arc_peak: float, product_id: StringName) -> void:
	from = start
	to = end
	seconds = maxf(flight_sec, 0.05)
	peak = arc_peak
	product = product_id
	name = "ThrownBottle"
	z_index = 20
	position = start


func _ready() -> void:
	global_position = from


## Flight fraction 0..1.
func fraction() -> float:
	return clampf(_t / seconds, 0.0, 1.0)


func is_broken() -> bool:
	return _broken


func _process(delta: float) -> void:
	if _broken:
		_linger += delta
		if _linger >= LINGER_SEC:
			queue_free()
		queue_redraw()
		return
	_t += delta
	global_position = from.lerp(to, fraction())
	if fraction() >= 1.0:
		_break()
	queue_redraw()


func _break() -> void:
	_broken = true
	global_position = to
	ScreenFx.shake(2.0, 0.12)  # US-057 hook: a small kick on the shatter (no-op under reduced motion)
	var reduced: bool = reduced_motion or GameSettings.reduced_motion()
	var tone: Tone = ThemeTokens.tone()
	var burst := CPUParticles2D.new()
	burst.name = "Shards"
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = SHARDS_REDUCED if reduced else SHARDS
	burst.lifetime = 0.55
	burst.direction = Vector2.UP
	burst.spread = 180.0
	burst.gravity = Vector2.ZERO
	burst.initial_velocity_min = 50.0 if reduced else 70.0
	burst.initial_velocity_max = 90.0 if reduced else 170.0
	burst.damping_min = 160.0
	burst.damping_max = 260.0
	burst.scale_amount_min = 1.5
	burst.scale_amount_max = 3.0
	burst.angular_velocity_min = -360.0
	burst.angular_velocity_max = 360.0
	var fade := Gradient.new()
	fade.set_color(0, tone.fg_color)
	fade.set_color(1, Color(tone.accent_color, 0.0))
	burst.color_ramp = fade
	add_child(burst)
	burst.emitting = true
	SfxEmitter.play_on(self, SOUND)


func _draw() -> void:
	var tone: Tone = ThemeTokens.tone()
	if _broken:
		# Shard stain on the floor, fading.
		var a: float = clampf(1.0 - _linger / LINGER_SEC, 0.0, 1.0)
		var ink := Color(tone.fg_color, 0.55 * a)
		for i: int in 7:
			var ang: float = float(i) * 0.9 + 0.4
			var r: float = 4.0 + float((i * 5) % 7)
			var at := Vector2(cos(ang), sin(ang) * 0.6) * r
			draw_line(at, at + Vector2(cos(ang * 2.0), sin(ang * 2.0)) * 2.5, ink, 1.0)
		return
	var t: float = fraction()
	var height: float = ThrowRules.arc_height(t, peak)
	# Shadow: on the ground, smaller and fainter the higher the bottle.
	var k: float = 1.0 - clampf(height / maxf(peak, 1.0), 0.0, 1.0) * 0.45
	_draw_ellipse(Vector2.ZERO, SHADOW_RADIUS * k, Color(tone.bg_color, 0.55 * k))
	var at := Vector2(0.0, -height)
	draw_set_transform(at, _t * SPIN_RAD_PER_SEC, Vector2.ONE * (1.0 + height * GROW_PER_PX))
	ProductGlyph.draw(self, Vector2.ZERO, product if not product.is_empty() else &"empty_bottle")
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in 16:
		var ang: float = TAU * float(i) / 16.0
		points.append(center + Vector2(cos(ang) * radius.x, sin(ang) * radius.y))
	draw_colored_polygon(points, color)
