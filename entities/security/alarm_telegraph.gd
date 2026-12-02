class_name AlarmTelegraph
extends Node2D
## Silent alarm telegraph (US-059; GDD §9.1 T2 "düğmeye uzanır 1,5 sn"): a child of the clerk's `Visual` on a silent alarm map, driven
## only by the owner's replicated result events (same order on every peer): `owner_reach` -> a ring around the clerk fills in
## `reach_sec` with a big "!" above it and a hand reaching down toward the counter (the "leaning" cue), `owner_reach_stop` -> gone,
## `owner_alarm_pressed` -> a short red pulse (no sound in the shop: it is a SILENT alarm). Visual only; never changes NpcVisual.
## Reduced motion: no pulse animation (the ring and "!" still show, the press shows as a steady ring for the same time).

const NODE_NAME := &"AlarmTelegraph"
const RING_RADIUS := 21.0
const RING_WIDTH := 3.5
const RING_POINTS := 40
const MARK_OFFSET := Vector2(0, -44)
const MARK_SIZE := 22
const HAND_FROM := Vector2(6, 2)
const HAND_TO := Vector2(18, 16)
const PRESS_SHOW_S := 1.2
const PULSE_GROW := 14.0

var reach_sec: float = 1.5
## Telegraph state (visual; tests read it).
var reaching: bool = false
var pressed_left: float = 0.0
var _t: float = 0.0


static func attach(visual: Node2D, owner_node: Node, reach_s: float) -> AlarmTelegraph:
	var existing: Node = visual.get_node_or_null(NodePath(String(NODE_NAME)))
	if existing != null:
		return existing as AlarmTelegraph
	var t := AlarmTelegraph.new()
	t.name = NODE_NAME
	t.reach_sec = maxf(reach_s, 0.05)
	t.z_index = 2
	visual.add_child(t)
	t.listen_to(owner_node)
	return t


## Connects the owner's reach events (every peer).
func listen_to(owner_node: Node) -> void:
	if owner_node == null:
		return
	for sig: StringName in [&"owner_reach", &"owner_reach_stop", &"owner_alarm_pressed"]:
		if owner_node.has_signal(sig):
			owner_node.connect(sig, _on_event.bind(sig))


## 0..1 ring fill (1 while the press pulse shows).
func progress() -> float:
	if pressed_left > 0.0:
		return 1.0
	return clampf(_t / reach_sec, 0.0, 1.0) if reaching else 0.0


func _on_event(_peer_id: int, kind: StringName) -> void:
	match kind:
		&"owner_reach":
			reaching = true
			_t = 0.0
		&"owner_reach_stop":
			reaching = false
		&"owner_alarm_pressed":
			reaching = false
			pressed_left = PRESS_SHOW_S
	queue_redraw()


func _process(delta: float) -> void:
	if reaching:
		_t += delta
		queue_redraw()
	if pressed_left > 0.0:
		pressed_left = maxf(pressed_left - delta, 0.0)
		queue_redraw()  # also clears the last frame when it runs out


func _draw() -> void:
	if not reaching and pressed_left <= 0.0:
		return
	var alert: Color = ThemeTokens.GAMEPLAY_ALERT
	draw_arc(Vector2.ZERO, RING_RADIUS, 0.0, TAU, RING_POINTS, Color(ThemeTokens.BG, 0.6), RING_WIDTH + 2.0)
	var p: float = progress()
	if p > 0.0:
		draw_arc(Vector2.ZERO, RING_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * p, RING_POINTS, alert, RING_WIDTH)
	if reaching:
		draw_line(HAND_FROM, HAND_TO, ThemeTokens.FG, 3.0)  # reaching under the counter
		draw_circle(HAND_TO, 3.0, ThemeTokens.FG)
	if pressed_left > 0.0 and not GameSettings.reduced_motion():
		var k: float = 1.0 - pressed_left / PRESS_SHOW_S
		draw_arc(Vector2.ZERO, RING_RADIUS + PULSE_GROW * k, 0.0, TAU, RING_POINTS, Color(alert, 1.0 - k), 2.0)
	var font: Font = ThemeDB.fallback_font
	var mark := "!"
	var size: Vector2 = font.get_string_size(mark, HORIZONTAL_ALIGNMENT_CENTER, -1, MARK_SIZE)
	var at: Vector2 = MARK_OFFSET + Vector2(-size.x * 0.5, 0)
	draw_string_outline(font, at, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_SIZE, 4, ThemeTokens.BG)
	draw_string(font, at, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_SIZE, alert)
