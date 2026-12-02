class_name LockpickGauge
extends Node2D
## Lock-pick gauge (US-060, KR-050): world-space view above the player who holds a locked door (not a full-screen menu: the picker keeps
## seeing the surroundings; moving away or releasing E cancels through the normal interaction). Child `LockGauge` of a Door with a lock.
## Local picker: a half-dial with the sweeping needle and the green sweet spot, and a row of pin dots; pressing the second action (Q / X,
## `Player.pin_press`, i.e. PlayerInput) while the needle is in the spot seats the pin (glow + tick), outside resets the pin (rattle,
## 0.4 s lockout, the host makes the noise). Rules and timing: `LockpickRun` (node-free); each attempt is reported to the host through
## `Door.report_pick` (S2: the host checks holder/order/pacing). Other players see only the pin dots (`Door.pins`, replicated).
## Bot-driven process (`--bot` / `--brain` / automation): an auto player presses the key (same report path), so bots open a locked door
## in a few seconds without any bot-file change.
## Colours: ThemeTokens; under reduced motion the needle is slower (`LockTuning.reduced_motion_speed_scale`) and there is no glow.

## Gauge origin above the picker's position and the dial geometry (px).
const OFFSET := Vector2(0.0, -34.0)
const RADIUS := 17.0
const PANEL_RADIUS := 24.0
const PIN_SPACING := 9.0
const PIN_RADIUS := 3.0
const PIN_ROW_Y := 10.0
const GLOW_FADE_PER_SEC := 3.0
const ARC_POINTS := 24
const EVENT_PIN := &"lock_pin"
const EVENT_MISS := &"lock_miss"

var _door: Door = null
var _tuning: LockTuning = null
var _run: LockpickRun = null
var _glow: float = 0.0


func _ready() -> void:
	_door = get_parent() as Door
	_tuning = LockTuning.load_default()
	top_level = true
	z_as_relative = false
	z_index = 60
	visible = false
	if _door == null:
		push_error("LockpickGauge: ebeveyn Door değil")
		set_process(false)
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	step(delta)


func _process(delta: float) -> void:
	refresh(delta)


## Whether a local mini game run is on (this peer holds the lock).
func has_run() -> bool:
	return _run != null


## One physics step: the local picker's run (needle, press, report); no run otherwise.
func step(delta: float) -> void:
	var holder: int = _door.picker_peer()
	if _door.is_picking_offered() and holder != 0 and holder == multiplayer.get_unique_id():
		if _run == null:
			_start_run()
		_tick_run(delta, holder)
	else:
		_run = null


## One view update: visibility, position above the picker, glow fade, redraw.
func refresh(delta: float) -> void:
	var holder: int = _door.picker_peer()
	var shown: bool = _door.is_picking_offered() and holder != 0
	var actor: Node2D = _actor_of(holder) if shown else null
	var anchor: Vector2 = actor.global_position if actor != null else _door.global_position
	if shown and _run == null and not FogView.is_seen(self, anchor):
		shown = false  # another player's lock in the dark: not shown (only the local picker's gauge always is)
	visible = shown
	if not shown:
		return
	global_position = anchor + OFFSET
	_glow = maxf(_glow - delta * GLOW_FADE_PER_SEC, 0.0)
	queue_redraw()


## Local picker started holding: a fresh run from the lock tier (`LockTuning`).
func _start_run() -> void:
	var tier: int = _door.lock_tier
	var speed: float = LockpickRules.effective_speed(_tuning.speed_for(tier), GameSettings.reduced_motion(),
		_tuning.reduced_motion_speed_scale)
	_run = LockpickRun.new(_tuning.pins_for(tier), _tuning.width_for(tier), speed, _tuning.miss_lockout_sec, randi())
	_glow = 0.0


func _tick_run(delta: float, holder: int) -> void:
	_run.step(delta)
	if _run.done():
		return
	var pressed: bool = false
	if bot_driven():
		pressed = _run.auto_wants_press(_tuning.bot_aim_fraction, _tuning.bot_reaction_sec)
	else:
		var actor: Node = _actor_of(holder)
		pressed = actor != null and actor.has_method(&"pin_press") and bool(actor.call(&"pin_press"))
	if not pressed:
		return
	match _run.press():
		LockpickRun.Event.HIT:
			_glow = 0.0 if GameSettings.reduced_motion() else 1.0
			SfxEmitter.play_on(_door, EVENT_PIN)
			_door.report_pick(true, _run.seated)
		LockpickRun.Event.MISS:
			SfxEmitter.play_on(_door, EVENT_MISS)
			_door.report_pick(false, _run.seated)


## Whether this process is driven by a bot/brain/automation instead of a person (the auto player presses the key).
static func bot_driven() -> bool:
	return Args.is_automated() or not Args.bot_path.is_empty() or not Args.brain.is_empty()


## The player node with authority `peer_id` (interaction actors group); null if none.
func _actor_of(peer_id: int) -> Node2D:
	if peer_id <= 0:
		return null
	for node: Node in get_tree().get_nodes_in_group(Interactable.ACTOR_GROUP):
		if node.get_multiplayer_authority() == peer_id and node is Node2D:
			return node as Node2D
	return null


func _draw() -> void:
	if _door == null:
		return
	var total: int = _tuning.pins_for(_door.lock_tier)
	var seated: int = _run.seated if _run != null else _door.pins
	var half: float = maxf(total * PIN_SPACING * 0.5 + 4.0, 14.0)
	var panel: Color = ThemeTokens.SURFACE
	panel.a = 0.92
	if _run != null:
		_draw_dial(panel)
	else:
		draw_rect(Rect2(-half, PIN_ROW_Y - 7.0, half * 2.0, 14.0), panel)
	for i: int in total:
		var at := Vector2((i - (total - 1) * 0.5) * PIN_SPACING, PIN_ROW_Y)
		if i < seated:
			draw_circle(at, PIN_RADIUS, ThemeTokens.ACCENT)
		else:
			draw_arc(at, PIN_RADIUS, 0.0, TAU, 12, ThemeTokens.MUTED, 1.0)


## Half-dial of the local picker: panel, track, sweet spot, needle (alert colour during the lockout), glow ring on a seated pin.
func _draw_dial(panel: Color) -> void:
	var points := PackedVector2Array([Vector2.ZERO])
	for i: int in ARC_POINTS + 1:
		points.append(Vector2.from_angle(PI + PI * i / ARC_POINTS) * PANEL_RADIUS)
	draw_colored_polygon(points, panel)
	draw_rect(Rect2(-PANEL_RADIUS, 0.0, PANEL_RADIUS * 2.0, PIN_ROW_Y + 7.0), panel)
	draw_arc(Vector2.ZERO, RADIUS, PI, TAU, ARC_POINTS, ThemeTokens.LINE, 2.0)
	var out: bool = _run.locked_out()
	var spot: Color = ThemeTokens.GAMEPLAY_CASH
	if out:
		spot.a = 0.35
	var from_a: float = PI + (_run.center - _run.width * 0.5) * PI
	var to_a: float = PI + (_run.center + _run.width * 0.5) * PI
	draw_arc(Vector2.ZERO, RADIUS, from_a, to_a, 12, spot, 5.0)
	var needle_color: Color = ThemeTokens.GAMEPLAY_ALERT if out else ThemeTokens.FG
	draw_line(Vector2.ZERO, Vector2.from_angle(PI + _run.needle() * PI) * (RADIUS + 3.0), needle_color, 2.0)
	draw_circle(Vector2.ZERO, 2.5, needle_color)
	if _glow > 0.0:
		var glow: Color = ThemeTokens.ACCENT
		glow.a = _glow
		draw_arc(Vector2.ZERO, RADIUS + (1.0 - _glow) * 8.0, PI, TAU, ARC_POINTS, glow, 2.0)
