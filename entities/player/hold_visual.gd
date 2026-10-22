class_name PlayerHoldVisual
extends Node2D
## Held / rescue readability layer (US-023a; GB-07, GB-12; GDD §9.3 PULL, §14.1 rule 2). Child of PlayerVisual (created in its
## `_ready`), drawn above the puppet and name label on every peer. Reads only the replicated hold state (`Player.is_held()`,
## `hold_left()`, `is_free()`; PlayerStatus, host-authoritative) and the holder's replicated `net_hold_peer` (NPC parent of a
## VisionRules.NPC_VISUAL_GROUP visual, duck typed): no new network field, no RPC (KR-003: visual only).
## - HELD: feeds the puppet's held pose (`Puppet.set_held`, direction to the holder) and draws a countdown ring above the name label
##   (fixed anchor, independent of animation): alert-coloured arc = share of the window left, whole seconds left in the middle (6..0),
##   a short pulse at each second tick.
## - HELD -> FREE (a PULL; caught is CAUGHT, not FREE): puppet stagger (<= 0.4 s) + the "rescued" moment, `tr(RESCUED_KEY)` popping
##   below the feet and fading (RESCUED_SEC) with a burst ring around the body in the player colour.
## Reduced motion (Puppet.is_reduced_motion): no pulse, pop, rise or burst; ring, digit and text stay (PuppetHoldPose).
## Teammates are drawn above fog (PlayerVisual z_index), so the ring follows the same rule as the teammate itself (GDD §6.5).

const RESCUED_KEY := &"PUPPET_RESCUED"
## Ring (px): centre height above the puppet's marker anchor (clears the name label; TeamMarkers.RESCUE_ANCHOR mirrors it), radius,
## arc thickness, backing disc margin, segments.
const RING_ABOVE_ANCHOR := 45.0
const RING_RADIUS := 14.0
const RING_WIDTH := 3.5
const RING_BACK := 3.0
const RING_SEGMENTS := 40
const RING_TRACK_ALPHA := 0.35
const BACK_ALPHA := 0.85
## Digit and rescued text sizes (px) and outline.
const DIGIT_SIZE := 17
const TEXT_SIZE := 18
const OUTLINE := 4
## "Rescued" text centre below the feet (px): the top-centre HUD notices ("<name> kurtarıldı.") cover the space above a puppet near
## the screen centre, which is where the rescuer and the rescued look at that moment.
const RESCUED_TEXT_OFFSET := Vector2(0.0, 26.0)
## Burst ring of the rescued moment around the body: centre, start radius, growth over BURST_SEC (px, s), line width.
const BURST_CENTER := Vector2(0.0, -20.0)
const BURST_START := 20.0
const BURST_GROW := 22.0
const BURST_SEC := 0.35
const BURST_WIDTH := 3.0

var _player: Player = null
var _puppet: Puppet = null
## Ring centre (local px).
var _ring_center: Vector2 = Vector2.ZERO
var _held: bool = false
var _left: float = 0.0
var _window: float = 0.0
var _toward: Vector2 = Vector2.ZERO
## Age of the rescued moment (s; -1 = none).
var _rescued_age: float = -1.0
## Rescued moments shown on this peer (test/diagnostics).
var rescues: int = 0


## Player and its puppet; the ring sits RING_ABOVE_ANCHOR above the puppet's fixed marker anchor (above the name label).
func setup(player: Player, puppet: Puppet) -> void:
	_player = player
	_puppet = puppet
	_ring_center = puppet.marker_anchor() - Vector2(0.0, RING_ABOVE_ANCHOR)


func _process(delta: float) -> void:
	if _player == null or _puppet == null:
		return
	advance(delta)


## One frame (tests call it directly): reads the status, feeds the puppet, ages the rescued moment.
func advance(delta: float) -> void:
	var held: bool = _player.is_held()
	if held and not _held:
		_window = _player.hold_left()
		_rescued_age = -1.0
	elif _held and not held and _player.is_free():
		_puppet.stagger()
		_rescued_age = 0.0
		rescues += 1
	_held = held
	if held:
		_left = _player.hold_left()
		_window = maxf(_window, _left)
		_toward = holder_direction()
	_puppet.set_held(held, _toward)
	if _rescued_age >= 0.0:
		_rescued_age += maxf(delta, 0.0)
		if not PuppetHoldPose.is_rescued_visible(_rescued_age):
			_rescued_age = -1.0
			queue_redraw()
	if held or _rescued_age >= 0.0:
		queue_redraw()


func is_showing_ring() -> bool:
	return _held


func is_showing_rescued() -> bool:
	return _rescued_age >= 0.0


## Number in the ring (6..0; -1 if no ring).
func ring_digit() -> int:
	return PuppetHoldPose.ring_digit(_left) if _held else -1


func ring_fraction() -> float:
	return PuppetHoldPose.ring_fraction(_left, _window) if _held else 0.0


func ring_center() -> Vector2:
	return _ring_center


## World direction from this player to the NPC holding it (zero if none is found); the holder publishes `net_hold_peer`.
func holder_direction() -> Vector2:
	var peer: int = _player.peer_id()
	for visual: Node in get_tree().get_nodes_in_group(VisionRules.NPC_VISUAL_GROUP):
		var npc: Node2D = visual.get_parent() as Node2D
		if npc == null:
			continue
		var holds: Variant = npc.get(&"net_hold_peer")
		if typeof(holds) == TYPE_INT and int(holds) == peer and peer != 0:
			var d: Vector2 = npc.global_position - _player.global_position
			return d.normalized() if d.length_squared() > PuppetHoldPose.MIN_DIRECTION_SQ else Vector2.ZERO
	return Vector2.ZERO


func _draw() -> void:
	var tone: Tone = ThemeTokens.tone()
	var font: Font = tone.font if tone.font != null else ThemeDB.fallback_font
	var reduced: bool = Puppet.is_reduced_motion()
	if _held:
		_draw_ring(tone, font, reduced)
	if _rescued_age >= 0.0:
		_draw_rescued(tone, font, reduced)


func _draw_ring(tone: Tone, font: Font, reduced: bool) -> void:
	draw_set_transform(_ring_center, 0.0, Vector2.ONE * PuppetHoldPose.ring_pulse(_left, reduced))
	draw_circle(Vector2.ZERO, RING_RADIUS + RING_BACK, Color(tone.bg_color, BACK_ALPHA), true, -1.0, true)
	draw_arc(Vector2.ZERO, RING_RADIUS, 0.0, TAU, RING_SEGMENTS, Color(tone.muted_color, RING_TRACK_ALPHA), RING_WIDTH, true)
	var share: float = ring_fraction()
	if share > 0.0:
		var start: float = -PI * 0.5
		draw_arc(Vector2.ZERO, RING_RADIUS, start, start + TAU * share, maxi(2, ceili(RING_SEGMENTS * share)),
			ThemeTokens.GAMEPLAY_ALERT, RING_WIDTH, true)
	_draw_centered(font, str(ring_digit()), Vector2.ZERO, DIGIT_SIZE, tone.fg_color, tone.bg_color)
	draw_set_transform(Vector2.ZERO)


func _draw_rescued(tone: Tone, font: Font, reduced: bool) -> void:
	var alpha: float = PuppetHoldPose.rescued_alpha(_rescued_age)
	if not reduced and _rescued_age < BURST_SEC:
		var t: float = _rescued_age / BURST_SEC
		draw_arc(BURST_CENTER, BURST_START + BURST_GROW * t, 0.0, TAU, RING_SEGMENTS,
			Color(_puppet.accent_color(), 1.0 - t), BURST_WIDTH, true)
	var at: Vector2 = RESCUED_TEXT_OFFSET - Vector2(0.0, PuppetHoldPose.rescued_rise(_rescued_age, reduced))
	draw_set_transform(at, 0.0, Vector2.ONE * PuppetHoldPose.rescued_scale(_rescued_age, reduced))
	_draw_centered(font, tr(RESCUED_KEY), Vector2.ZERO, TEXT_SIZE, Color(tone.fg_color, alpha), Color(tone.bg_color, alpha))
	draw_set_transform(Vector2.ZERO)


## Text centred on `center` with an outline.
func _draw_centered(font: Font, text: String, center: Vector2, font_size: int, color: Color, outline: Color) -> void:
	var size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var base := Vector2(center.x - size.x * 0.5, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTLINE, outline)
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
