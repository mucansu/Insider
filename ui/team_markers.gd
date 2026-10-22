class_name TeamMarkers
extends Control
## Teammate markers (US-011c; GDD §6.5): the teammate is always drawn fully (puppet lives in entities); this layer adds two markers only: a "seen" eye above an on-screen teammate (exposure 2),
## and for an off-screen teammate an edge arrow in their scarf colour (PLAYER_COLORS[slot]) with the eye beside it when seen. Who saw is never shown (§2.9). World -> screen uses the viewport canvas transform.
## Reads only S3 and the S3 addendum from Game (players()/players_changed, player_world_position(peer), player_exposure(peer)/player_exposure_changed); local peer is Net.local_peer_id().
## Hidden (no warning) if Game gives no position; only arrows if no exposure API. HUD calls `bind()` and `advance()` per frame.
## US-023a (held teammate; GB-07, GB-12): with `team_status` (the HUD's TeamStatus: held badge, seconds and share of the window left)
## an off-screen held teammate's arrow carries a countdown disc inward of it (alert arc = share left, seconds left in the middle); the
## same "teammate info is outside the fog" rule as the arrow itself (GDD §6.5). When the local player's E target is the PULL
## (`rescue_prompt`, set by the HUD from its prompt row) a "[E] ÇEK" chip (HUD_PROMPT + HUD_RESCUE_PROMPT, key name by active device)
## stands over the nearest on-screen held teammate, beside its world countdown ring (entities/player/hold_visual.gd).

## Distance of the arrow centre from the screen edge (px).
const EDGE_MARGIN := 28.0
## Arrow length and "seen" eye size (screen px): GDD §14.1 gameplay marker >= 22 px at 1280x720
## (eye 16 world px x camera 1.5 = 24).
const ARROW_SIZE := 26.0
const SEEN_ICON_SIZE := 24.0
## Fixed world anchor of the "seen" eye: above the player centre (above the puppet's head,
## animation-independent, §14.1 rule 2).
const SEEN_ANCHOR := Vector2(0.0, -40.0)
## Distance of the eye beside the arrow from the arrow centre (inward).
const ARROW_EYE_GAP := 30.0
const OUTLINE_WIDTH := 3.0
## Closest distance of the arrow to an HUD block (px).
const ARROW_CLEARANCE := 6.0
## Held teammate (US-023a): countdown disc beside the arrow (screen px): radius, gap from the arrow centre (inward), arc width, digit
## size. The "seen" eye moves inward past the disc.
const HELD_DISC_RADIUS := 13.0
const HELD_DISC_GAP := 30.0
const HELD_ARC_WIDTH := 3.0
const HELD_TRACK_ALPHA := 0.35
const HELD_SEGMENTS := 32
const HELD_DIGIT_SIZE := 16
const TEXT_OUTLINE := 4
## "[E] ÇEK" chip: world anchor of its left-middle point, right of the held puppet's countdown ring at the same height (ring centre
## = puppet marker anchor 54 + PlayerHoldVisual.RING_ABOVE_ANCHOR 45 above the player; ring radius 14 + backing 3 + gap 6; mirrored,
## checked in test_hold_readability.gd); padding, font size, border (px). Beside rather than above: a lower stack stays clearer of the
## HUD notices at the top centre.
const RESCUE_ANCHOR := Vector2(23.0, -99.0)
const RESCUE_ACTION := &"interact"
const RESCUE_TEXT_KEY := &"HUD_RESCUE_PROMPT"
const PROMPT_KEY := &"HUD_PROMPT"
const CHIP_PAD := Vector2(8.0, 4.0)
const CHIP_FONT_SIZE := 18
const CHIP_BORDER := 2.0

## World -> screen transform for tests (Vector2 -> Vector2); falls back to the viewport canvas transform if invalid.
var world_to_screen: Callable
## HUD blocks the arrow must not cover (HUD sets: cash, team list, ladder, badge, prompt); an arrow landing on a visible
## block is pushed along the edge to the block's inward side.
var avoid: Array[Control] = []
## HUD's crew status (US-023a; held badge, seconds/share left); null = no held markers.
var team_status: TeamStatus = null
## The local player's E prompt row is the PULL (US-023a; HUD sets it from `_refresh_prompt`).
var rescue_prompt: bool = false

var game: Object = null
var net: Object = null
## peer -> exposure (0..2), from the signal.
var _exposure: Dictionary = {}
## Last computed markers; see `markers()`.
var _markers: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## Whether Game has the position API (S3 addendum).
static func supports(source: Object) -> bool:
	return source != null and source.has_method(&"player_world_position") and source.has_method(&"players")


func bind(source_game: Object, source_net: Object) -> void:
	game = source_game
	net = source_net
	visible = supports(game) and net != null
	if not visible:
		return
	game.connect(&"players_changed", _read_exposures)
	if ExposureBadge.supports(game):
		game.connect(&"player_exposure_changed", _on_exposure_changed)
	_read_exposures()
	refresh()


## Called every frame by the HUD; does nothing if Game/Net was freed before the HUD on shutdown.
func advance(_delta: float) -> void:
	if visible and is_instance_valid(game) and is_instance_valid(net):
		refresh()


## Last computed markers: {"peer", "kind" (&"seen" | &"arrow"), "pos" (screen), "angle" (arrow direction, rad),
## "color" (scarf colour), "seen" (bool)}; arrows also carry "held" (bool), "seconds" (int, -1 unknown) and "progress" (share of
## the window left, -1 unknown); a &"rescue" chip carries "text" ("pos" = left-middle point). No marker for an on-screen, unseen,
## un-targeted teammate.
func markers() -> Array[Dictionary]:
	return _markers


## If the target screen point is outside `rect`, the point where the ray from the `rect` centre to the target crosses the `rect` edge;
## if inside, the target itself.
static func edge_point(target: Vector2, rect: Rect2) -> Vector2:
	var center: Vector2 = rect.get_center()
	var d: Vector2 = target - center
	var t: float = 1.0
	if absf(d.x) > 0.0:
		t = minf(t, rect.size.x / 2.0 / absf(d.x))
	if absf(d.y) > 0.0:
		t = minf(t, rect.size.y / 2.0 / absf(d.y))
	return center + d * t


## If `pos` on the `inner` edge falls on one of the `blocks` rects (grown by half arrow length + margin), it is pushed
## perpendicular to the edge, inward past the block (below it on the top edge, to its right on the left, ...).
static func push_clear(pos: Vector2, inner: Rect2, blocks: Array[Rect2], half: float) -> Vector2:
	var out: Vector2 = pos
	for block: Rect2 in blocks:
		var grown: Rect2 = block.grow(half)
		if not grown.has_point(out):
			continue
		if is_equal_approx(out.y, inner.position.y):
			out.y = grown.end.y
		elif is_equal_approx(out.y, inner.end.y):
			out.y = grown.position.y
		elif is_equal_approx(out.x, inner.position.x):
			out.x = grown.end.x
		else:
			out.x = grown.position.x
	return out


func refresh() -> void:
	_markers.clear()
	var screen := Rect2(Vector2.ZERO, size)
	var inner: Rect2 = screen.grow(-EDGE_MARGIN)
	var players: Dictionary = game.call(&"players")
	var local_id: int = int(net.call(&"local_peer_id"))
	var ids: Array = players.keys()
	ids.sort()
	var blocks: Array[Rect2] = []
	for c: Control in avoid:
		if is_instance_valid(c) and c.is_visible_in_tree():
			blocks.append(Rect2(c.global_position - global_position, c.size))
	var local_world: Vector2 = game.call(&"player_world_position", local_id)
	var rescue: Dictionary = {}
	var rescue_d: float = INF
	for i: int in ids.size():
		var peer: int = ids[i]
		if peer == local_id:
			continue
		var world: Vector2 = game.call(&"player_world_position", peer)
		if not world.is_finite():
			continue  # player does not exist yet
		var seen: bool = int(_exposure.get(peer, EyeIcon.HIDDEN)) >= EyeIcon.SEEN
		var held: bool = is_held(peer)
		var at: Vector2 = _to_screen(world)
		if screen.has_point(at):
			if held and rescue_prompt and local_world.is_finite() and world.distance_squared_to(local_world) < rescue_d:
				rescue_d = world.distance_squared_to(local_world)
				rescue = {"peer": peer, "kind": &"rescue", "pos": _to_screen(world + RESCUE_ANCHOR), "angle": 0.0,
					"color": _slot_color(players[peer], i), "seen": seen, "text": rescue_text()}
			if seen:
				var anchor: Vector2 = _to_screen(world + SEEN_ANCHOR)
				anchor.y = maxf(anchor.y, SEEN_ICON_SIZE / 2.0)
				_markers.append({"peer": peer, "kind": &"seen", "pos": anchor, "angle": 0.0,
					"color": _slot_color(players[peer], i), "seen": true})
			continue
		var pos: Vector2 = push_clear(edge_point(at, inner), inner, blocks, ARROW_SIZE / 2.0 + ARROW_CLEARANCE)
		_markers.append({"peer": peer, "kind": &"arrow", "pos": pos,
			"angle": (at - inner.get_center()).angle(), "color": _slot_color(players[peer], i), "seen": seen,
			"held": held, "seconds": team_status.seconds_left(peer) if held else -1,
			"progress": team_status.progress(peer) if held else -1.0})
	if not rescue.is_empty():
		_markers.append(rescue)
	queue_redraw()


## Whether the teammate is held (US-023a; TeamStatus badge); false without a team status.
func is_held(peer: int) -> bool:
	return team_status != null and team_status.badge(peer) == TeamStatus.Badge.HELD


## "[E] ÇEK" chip text: the HUD prompt format with the active device's key name (action only if no key).
static func rescue_text() -> String:
	var action: String = TranslationServer.translate(RESCUE_TEXT_KEY)
	var hint: String = UiInput.action_hint(RESCUE_ACTION)
	return action if hint.is_empty() else TranslationServer.translate(PROMPT_KEY) % [hint, action]


func _draw() -> void:
	for m: Dictionary in _markers:
		var pos: Vector2 = m["pos"]
		if m["kind"] == &"arrow":
			var dir := Vector2.from_angle(float(m["angle"]))
			_draw_arrow(pos, dir, m["color"])
			var eye_gap: float = ARROW_EYE_GAP
			if bool(m.get("held", false)):
				_draw_held_disc(pos - dir * HELD_DISC_GAP, int(m["seconds"]), float(m["progress"]))
				eye_gap += HELD_DISC_GAP
			if m["seen"]:
				EyeIcon.draw_eye(self, pos - dir * eye_gap, SEEN_ICON_SIZE, EyeIcon.SEEN)
		elif m["kind"] == &"rescue":
			_draw_rescue_chip(pos, str(m["text"]))
		else:
			EyeIcon.draw_eye(self, pos, SEEN_ICON_SIZE, EyeIcon.SEEN)


func _draw_arrow(center: Vector2, dir: Vector2, color: Color) -> void:
	draw_arrow(self, center, dir, color, ARROW_SIZE)


## Countdown disc of an off-screen held teammate: alert arc = share left (full if unknown), seconds left in the middle.
func _draw_held_disc(center: Vector2, seconds: int, progress: float) -> void:
	var tone: Tone = ThemeTokens.tone()
	draw_circle(center, HELD_DISC_RADIUS + OUTLINE_WIDTH, tone.bg_color, true, -1.0, true)
	var track: Color = tone.muted_color
	track.a = HELD_TRACK_ALPHA
	draw_arc(center, HELD_DISC_RADIUS, 0.0, TAU, HELD_SEGMENTS, track, HELD_ARC_WIDTH, true)
	var share: float = progress if progress >= 0.0 else 1.0
	if share > 0.0:
		draw_arc(center, HELD_DISC_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * share, maxi(2, ceili(HELD_SEGMENTS * share)),
			ThemeTokens.GAMEPLAY_ALERT, HELD_ARC_WIDTH, true)
	if seconds >= 0:
		_draw_text_centered(str(seconds), center, HELD_DIGIT_SIZE, tone.fg_color, tone.bg_color)


## "[E] ÇEK" chip: `anchor` = left-middle point (screen px); ground-colour panel with an alert border.
func _draw_rescue_chip(anchor: Vector2, text: String) -> void:
	var tone: Tone = ThemeTokens.tone()
	var font: Font = _font()
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, CHIP_FONT_SIZE)
	var box_size: Vector2 = Vector2(text_size.x, font.get_height(CHIP_FONT_SIZE)) + CHIP_PAD * 2.0
	var box := Rect2(Vector2(anchor.x, maxf(anchor.y - box_size.y * 0.5, 0.0)), box_size)
	draw_rect(box, tone.bg_color)
	draw_rect(box, ThemeTokens.GAMEPLAY_ALERT, false, CHIP_BORDER)
	_draw_text_centered(text, box.get_center(), CHIP_FONT_SIZE, tone.fg_color, tone.bg_color)


func _draw_text_centered(text: String, center: Vector2, font_size: int, color: Color, outline: Color) -> void:
	var font: Font = _font()
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var base := Vector2(center.x - text_size.x * 0.5,
		center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, TEXT_OUTLINE, outline)
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _font() -> Font:
	var font: Font = ThemeTokens.tone().font
	return font if font != null else ThemeDB.fallback_font


## Edge arrow (tip toward `dir`, outlined in the ground colour); the escape arrow uses it too (US-038).
static func draw_arrow(canvas: CanvasItem, center: Vector2, dir: Vector2, color: Color, arrow_size: float) -> void:
	var side: Vector2 = dir.orthogonal() * arrow_size * 0.45
	var tip: Vector2 = center + dir * arrow_size * 0.5
	var back: Vector2 = center - dir * arrow_size * 0.5
	var points := PackedVector2Array([tip, back + side, center - dir * arrow_size * 0.25, back - side])
	var outline: PackedVector2Array = points.duplicate()
	outline.append(tip)
	canvas.draw_polyline(outline, ThemeTokens.tone().bg_color, OUTLINE_WIDTH * 2.0, true)
	canvas.draw_colored_polygon(points, color)


func _to_screen(world: Vector2) -> Vector2:
	if world_to_screen.is_valid():
		return world_to_screen.call(world)
	return get_viewport().get_canvas_transform() * world


## S3: Game publishes a join slot, not a colour; colour comes from the slot (index if no slot).
static func _slot_color(info: Variant, index: int) -> Color:
	var slot: int = index
	if info is Dictionary and typeof((info as Dictionary).get("slot")) == TYPE_INT:
		slot = int((info as Dictionary)["slot"])
	return ThemeTokens.PLAYER_COLORS[posmod(slot, ThemeTokens.PLAYER_COLORS.size())]


func _read_exposures() -> void:
	_exposure.clear()
	if not ExposureBadge.supports(game):
		return
	var players: Dictionary = game.call(&"players")
	for peer: int in players:
		_exposure[peer] = int(game.call(&"player_exposure", peer))


func _on_exposure_changed(peer: int, value: int) -> void:
	_exposure[peer] = value
