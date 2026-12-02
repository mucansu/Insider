class_name ThrowableBottle
extends Node2D
## Free empty bottle on the floor (US-056; S4 markers, S7): one per level `Bottle<n>` marker (MARKER CONTRACT: the level adds
## `Bottle1..n`; no marker = no bottle). Built at runtime on every peer with the same names under `<props_root>/Bottles` (`populate`,
## idempotent; PlayerThrow calls it on ready), so RPC/sync paths match. `Take` Interactable (E, the product's `take_sec`, innocent):
## empty-handed players only; on completion the host puts `PRODUCT` (data/props/products/empty_bottle.tres, price 0, throwable) into the
## hand and marks the bottle `taken` (replicated, on change reliable): hidden and disabled on every peer. One-off in v0.

const MARKER_PREFIX := &"Bottle"
const CONTAINER_NAME := "Bottles"
const PRODUCT := &"empty_bottle"
const TAKE_RANGE := 36.0
const TAKE_NAME := "Take"
const SYNC_NAME := "BottleSync"
## Level meta set once the bottles are built (or queued) on this peer.
const BUILT_META := &"us056_bottles"

## Replicated state (host writes).
var taken: bool = false:
	set = _set_taken
var index: int = 0

var _take: Interactable = null


## Builds the level's bottles once per peer (deferred: may be called during a child's ready). Returns the number of markers found.
static func populate(level: Node) -> int:
	if level == null or not level.has_method(&"marker_sequence") or not level.has_method(&"props_root"):
		return 0
	if level.has_meta(BUILT_META):
		return 0
	level.set_meta(BUILT_META, true)
	var markers: Array = level.call(&"marker_sequence", MARKER_PREFIX) as Array
	if markers.is_empty():
		return 0
	var root: Node2D = level.call(&"props_root") as Node2D
	if root == null:
		return 0
	var container := Node2D.new()
	container.name = CONTAINER_NAME
	for i: int in markers.size():
		var marker: Node2D = markers[i] as Node2D
		if marker == null:
			continue
		var bottle := ThrowableBottle.new()
		bottle.setup(i + 1, root.to_local(marker.global_position))
		container.add_child(bottle)
	root.add_child.call_deferred(container)
	return markers.size()


func setup(marker_index: int, at: Vector2) -> void:
	index = marker_index
	name = "%s%d" % [MARKER_PREFIX, marker_index]
	position = at
	var def: ShopProduct = ShopProduct.of(PRODUCT)
	_take = Interactable.new()
	_take.name = TAKE_NAME
	_take.action_key = def.take_key if def != null else ""
	_take.hold_time = def.take_sec if def != null else 0.0
	_take.interact_range = TAKE_RANGE
	_take.innocent = true
	var need := InteractionRequirement.new()
	need.required_tag = HeistRules.FREE_HANDS_TAG
	need.forbidden_tag = PlayerHand.TAG_HOLDING
	_take.requirement = need
	_take.completed.connect(_on_take)
	add_child(_take)
	add_child(_make_sync())


func take_interactable() -> Interactable:
	return _take


## Host only (Interactable.completed).
func _on_take(peer_id: int) -> void:
	if taken:
		return
	var hand: PlayerHand = ShopItemPoint.hand_of(self, peer_id)
	if hand != null and hand.host_give(PRODUCT, true):
		taken = true


func _set_taken(value: bool) -> void:
	taken = value
	visible = not taken
	if _take != null:
		_take.enabled = not taken


func _draw() -> void:
	# Lying bottle: the product glyph turned on its side, with a small floor shadow.
	var tone: Tone = ThemeTokens.tone()
	draw_rect(Rect2(Vector2(-8.0, 3.0), Vector2(16.0, 3.0)), Color(tone.bg_color, 0.5))
	draw_set_transform(Vector2.ZERO, PI * 0.5, Vector2.ONE)
	ProductGlyph.draw(self, Vector2.ZERO, PRODUCT)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _make_sync() -> MultiplayerSynchronizer:
	var config := SceneReplicationConfig.new()
	var path := NodePath(".:taken")
	config.add_property(path)
	config.property_set_spawn(path, false)
	config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = SYNC_NAME
	sync.replication_config = config
	return sync
