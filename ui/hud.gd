class_name Hud
extends CanvasLayer
## In-game HUD (US-003 AC2, AC3): team cash, ping, player list, session event notices, interaction prompt ("[E] action", key name by active device) and progress, pause menu. Game adds it as Game.HUD_SCENE on level load (S3).
## Hosts the alert ladder (US-013), heist end screen (US-013), exposure badge and team markers (US-011c), escape panel and escape arrow (US-038), fed by the S3 addendum.
## US-049 (job prep): a prep-locked target's prompt reads "crew gathering (n)" (PREP_PROMPT_KEY, n = players in the session,
## no key hint); the host gets a reminder toast every PREP_REMINDER_S of prep (Game `heist_prep_s`).
## IS-114 (GB-13): in prep a start marker (HeistStartMarker: ring + "START" tag on every peer, edge arrow for the host) and a
## permanent prep line under the escape panel (KR-045: the start point is the van; wording in `prep_line_key`).
## US-052: when a level opens, the in-session heat notice (`HeatNotice.lines`: hot neighbourhood, recognised players) shows as toasts.
## US-031a (lobby v0): the prep line carries "at the van n/m" (escape zone members / session players, local count, no RPC); the host's
## start line reads "everyone here? n/m · [E] START", "[E] START" once all are in, plus a one-time "crew complete" toast.
## US-053: `SELF_ONLY_EVENTS` (prep recognition) toast only on that player's screen (EVENT_PREP_RECOGNIZED, 4 s).
## Reads only S1/S3 signals and functions plus the local player's S7 signals. Tests swap `net` and `game` for fakes before adding to the scene; time can be advanced with `advance()`.

const PING_INTERVAL_SEC := 1.0
## At or above this value shown in the alert colour (GDD §12 test latency 150 ms).
const PING_WARN_MS := 150
const TOAST_SECONDS := 4.0
const TOAST_FADE_SECONDS := 0.5
const TOAST_WIDTH := 420.0
const MAX_TOASTS := 3
## US-023a (Fable condition): the "X is held" notice lives at most the hold window (event `window`, else TOAST_SECONDS) and is
## removed at once when that player's hold ends (rescued / caught / job result); the "X was pulled free" notice lasts this long (s).
const RESCUED_TOAST_SECONDS := 2.0
const RESCUED_EVENT := &"player_rescued"
const CAUGHT_EVENT := &"player_caught"
## How long the bar stays on screen after an interaction ends.
const INTERACTION_LINGER_SEC := 0.6
const CASH_FLASH_SEC := 0.35
const CASH_FLASH_ALPHA := 0.35
const SWATCH_SIZE := Vector2(10, 10)
## Max name width (px) in the team list; longer names are ellipsised.
const PLAYER_NAME_MAX_WIDTH := 170.0
## Session event key: EVENT_<KIND> (e.g. &"police_called" -> EVENT_POLICE_CALLED).
const EVENT_KEY_PREFIX := "EVENT_"
## Text keys for events that do not fit the pattern (kind -> key).
const EVENT_KEY_OVERRIDES := {&"owner_discover": "EVENT_OWNER_DISCOVERED"}
## Events with no notice: another HUD element already shows them (alert_level -> alert ladder, US-013;
## cover_broken -> cover row in the escape panel, US-042).
const SILENT_EVENTS: Array[StringName] = [&"alert_level", &"cover_broken"]
## Events shown only when the named data field is true (kind -> field). IS-096 (US-037 decision): `npc_pushed` toasts only for a
## calm shove; heated shoves stay silent (no spam during a chase).
const CONDITIONAL_EVENTS := {&"npc_pushed": "calm"}
## Event data field naming the player (S3 addendum, US-008: player_held/caught/rescued {peer}); enters the text as {name}.
const EVENT_PEER_FIELD := "peer"
const EVENT_NAME_FIELD := "name"
## US-049: prompt key of a prep-locked interaction (same value as the core rule's PREP_PROMPT_KEY; ui does not reference core, §6)
## and the host's reminder period (core PREP_REMINDER_S); tests/unit/test_heist_phase.gd checks they match.
const PREP_PROMPT_KEY := "HUD_PREP_GATHERING"
const PREP_REMINDER_S := 30.0
## US-025: player font scale cap for the HUD (150% overlaps the top blocks at 1280x720; 125% fits).
const MAX_FONT_SCALE := 1.25
## IS-114: action key of the start point's prompt (Game HEIST_START_KEY; same value, checked in test_ui_heist_start.gd).
const START_ACTION_KEY := "INTERACT_HEIST_START"
## Action the prompt key name is taken from (S5).
const INTERACT_ACTION := &"interact"
## Input action of the second prompt row (US-010 Q / gamepad X; IS-091).
const ALT_ACTION := &"intimidate"
## IS-110 (GB-12): own-screen variants of player events (the held/caught player reads "you", not their own name).
const SELF_EVENT_KEYS := {&"player_held": "EVENT_PLAYER_HELD_SELF", &"player_caught": "EVENT_PLAYER_CAUGHT_SELF",
	&"player_joined": "EVENT_PLAYER_JOINED_SELF", &"camera_saw": "EVENT_CAMERA_SAW_SELF"}
## US-031b: events not shown on the host's own screen (the host made the change): the next level's vision mode took effect.
const CLIENT_ONLY_EVENTS: Array[StringName] = [&"vision_mode_changed"]
## US-031b: `vision_mode_changed` {"mode": int} enters the text as {mode} = the mode's menu name (MainMenu.VISION_KEYS).
const VISION_EVENT := &"vision_mode_changed"
const VISION_MODE_FIELD := "mode"
## US-031b (Fable): switching to directional tells clients how to aim (mouse / right stick).
const VISION_DIRECTIONAL_KEY := "EVENT_VISION_MODE_CHANGED_DIRECTIONAL"
## US-053 (KR-046): events shown only on the named player's own screen (others get no toast): the owner recognised you in prep.
const SELF_ONLY_EVENTS: Array[StringName] = [&"prep_recognized"]
## Event whose text carries the rescue window ({seconds}) and the PULL key ({key}, UiInput.action_hint).
const HELD_EVENT := &"player_held"
const HELD_WINDOW_FIELD := "window"
## US-023a: action key of the PULL prompt (PlayerStatus.RESCUE_KEY; same value, checked in test_hold_readability.gd); while the E row
## shows it, TeamMarkers draws the "[E] ÇEK" chip above the held teammate.
const RESCUE_ACTION_KEY := "INTERACT_RESCUE"

var net: Object = Net
var game: Object = Game
## For tests: if set, called with the error key instead of switching to the main menu.
var menu_override: Callable
## For tests: if set, called with the missing key instead of push_warning for missing text.
var warning_override: Callable
## IS-043: the F8 reporter (IssueReporter.active() when not set; tests inject a fake): the pause menu's "Report a problem" goes to
## it, and the frame drawn before the pause menu opens is held so the package shows the game, not the menu.
var reporter: Object = null

var _player: Node = null
## Action key of the nearby interaction target (S7 interaction_target_changed); empty = no target.
var _target_key: String = ""
## Target action key of the Q row (S7 interaction_alt_target_changed); empty = no target.
var _alt_target_key: String = ""
var _interaction_running: bool = false
var _interaction_elapsed: float = 0.0
var _interaction_duration: float = 0.0
var _interaction_linger: float = 0.0
## Notice panel -> remaining time (s).
var _toast_ttl: Dictionary = {}
## US-023a: held peer -> its "held" notice panel (removed when the hold ends); the last panel `show_toast` added.
var _held_toasts: Dictionary = {}
var _last_toast: Control = null
var _cash: int = 0
var _leaving: bool = false
## IS-110: crew status (held countdown / caught / escaped) per peer; badges in the crew list, big countdown for the local player.
var team_status := TeamStatus.new()
## peer -> badge Label in the crew list (rebuilt with the rows).
var _badges: Dictionary = {}
## US-049: prep reminders shown on this level (the HUD is rebuilt with every level).
var _prep_reminders: int = 0
## US-031a: the host's "crew complete" toast was shown on this level (once per level).
var _crew_ready_shown: bool = false

@onready var _root: Control = %Root
@onready var _cash_value: Label = %CashValue
@onready var _ping_label: Label = %PingLabel
@onready var _player_list: VBoxContainer = %PlayerList
@onready var _toasts: VBoxContainer = %Toasts
@onready var _prompt: Control = %Prompt
@onready var _prompt_label: Label = %PromptLabel
@onready var _prompt_alt_label: Label = %PromptAltLabel
@onready var _interaction: Control = %Interaction
@onready var _interaction_label: Label = %InteractionLabel
@onready var _interaction_bar: ProgressBar = %InteractionBar
@onready var _pause_menu: PauseMenu = %PauseMenu
@onready var _ping_timer: Timer = %PingTimer
@onready var _alert_ladder: AlertLadder = %AlertLadder
@onready var _heist_end: HeistEnd = %HeistEnd
@onready var _exposure_badge: ExposureBadge = %ExposureBadge
@onready var _team_markers: TeamMarkers = %TeamMarkers
@onready var _escape_panel: EscapePanel = %EscapePanel
@onready var _escape_arrow: EscapeArrow = %EscapeArrow
@onready var _held_countdown: Control = %HeldCountdown
@onready var _held_countdown_label: Label = %HeldCountdownLabel
## US-046 lite: the local player's held-item line and the hand it follows (null until a player is bound).
var _held_label: Label = null
var _hand: Node = null
## IS-114: start marker (world ring / host edge arrow) and the prep line panel + label (built in code).
var _start_marker: HeistStartMarker = null
var _prep_panel: PanelContainer = null
var _prep_label: Label = null


func _ready() -> void:
	ThemeTokens.apply(_root, MAX_FONT_SCALE)
	game.connect(&"team_cash_changed", _on_team_cash_changed)
	game.connect(&"players_changed", refresh_players)
	game.connect(&"session_event", _on_session_event)
	game.connect(&"local_player_changed", _bind_player)
	if game.has_signal(&"heist_finished"):
		game.connect(&"heist_finished", _on_heist_finished)
	net.connect(&"host_disconnected", _on_host_disconnected)
	net.connect(&"connection_failed", _on_connection_failed)
	_pause_menu.leave_requested.connect(_on_leave_requested)
	if reporter == null:
		reporter = IssueReporter.active()
	_pause_menu.report_requested.connect(_on_report_requested)
	_pause_menu.visibility_changed.connect(_on_pause_visibility_changed)
	_ping_timer.wait_time = PING_INTERVAL_SEC
	_ping_timer.timeout.connect(refresh_ping)
	_ping_timer.start()
	_held_label = _make_held_label()
	_interaction.hide()
	_prompt.hide()
	_held_countdown_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_held_countdown.hide()
	if game.has_method(&"heist_result"):
		team_status.apply_result(game.call(&"heist_result"))
	_set_cash(int(game.call(&"team_cash")), false)
	refresh_players()
	refresh_ping()
	_bind_player(game.call(&"local_player") as Node)
	_alert_ladder.warn = _warn_missing_text
	_alert_ladder.bind(game)
	_heist_end.warn = _warn_missing_text
	_heist_end.opened.connect(_pause_menu.close)
	_heist_end.menu_requested.connect(_on_leave_requested)
	_heist_end.bind(game, net)
	_exposure_badge.bind(game, net)
	_make_prep_line()
	var blocks: Array[Control] = [$Root/Frame/Layout/Top/CashPanel as Control,
		$Root/Frame/Layout/Top/Right as Control, _alert_ladder, _escape_panel, _exposure_badge, _prompt, _interaction,
		_held_countdown, _prep_panel]
	_team_markers.avoid = blocks
	_team_markers.team_status = team_status
	_team_markers.bind(game, net)
	# US-038: the escape panel shows the police timer large; the ladder's small timer only when there is no panel.
	_escape_panel.bind(game)
	_alert_ladder.show_timer = not EscapePanel.supports(game)
	_alert_ladder.refresh_timer()
	_escape_arrow.avoid = blocks
	_escape_arrow.bind(game)
	_make_start_marker(blocks)
	refresh_prep_line()
	show_heat_notice()  # US-052


func _process(delta: float) -> void:
	advance(delta)


## Observe only: when the last input's device changes the prompt key name updates (the event is not consumed).
func _input(event: InputEvent) -> void:
	if UiInput.note_input(event):
		_refresh_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _heist_end.is_open():
		return  # the pause menu does not open on the heist end screen
	var open: bool = is_pause_open()
	if (open and UiInput.is_pause_close_event(event)) or (not open and UiInput.is_pause_open_event(event)):
		toggle_pause()
		get_viewport().set_input_as_handled()


## Advances timed items (interaction bar, notices) by `delta` seconds.
func advance(delta: float) -> void:
	_tick_interaction(delta)
	_tick_toasts(delta)
	_alert_ladder.advance(delta)
	_team_markers.advance(delta)
	_escape_panel.advance(delta)
	_escape_arrow.advance(delta)
	_start_marker.advance(delta)
	refresh_prep_line()
	if team_status.advance(delta):
		refresh_status()
	_tick_crew_ready()
	_tick_prep_reminder()


func toggle_pause() -> void:
	if _pause_menu.is_open():
		_pause_menu.close()
	else:
		if reporter != null:
			reporter.call(&"hold_frame")  # IS-043: before the menu is drawn
		_pause_menu.open()


## IS-043: pause menu "Report a problem (F8)".
func _on_report_requested() -> void:
	if reporter != null:
		reporter.call(&"report", &"pause")


func _on_pause_visibility_changed() -> void:
	if not _pause_menu.visible and reporter != null:
		reporter.call(&"release_frame")


func is_pause_open() -> bool:
	return _pause_menu.is_open()


# --- team cash ---

## "1234567" -> "1.234.567" (separator by language, NUMBER_GROUP_SEPARATOR).
static func group_digits(value: int, separator: String) -> String:
	var digits: String = str(absi(value))
	var out: String = ""
	while digits.length() > 3:
		out = separator + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


## Seconds -> "m:ss" (rounded up; shows "0:01" until the counter reaches 0).
static func format_clock(seconds: float) -> String:
	var total: int = maxi(ceili(seconds), 0)
	return "%d:%02d" % [floori(total / 60.0), total % 60]


## Negative amounts (debt, KR-029) put the sign before the currency symbol: "-$100".
func format_cash(value: int) -> String:
	var text: String = tr(&"HUD_CASH_VALUE") % group_digits(absi(value), tr(&"NUMBER_GROUP_SEPARATOR"))
	return "-" + text if value < 0 else text


func _on_team_cash_changed(value: int) -> void:
	_set_cash(value, value != _cash)


func _set_cash(value: int, flash: bool) -> void:
	_cash = value
	_cash_value.text = format_cash(value)
	# Debt (US-041, KR-029): negative cash in the alert token colour (theme variation; overrides are forbidden, S9).
	_cash_value.theme_type_variation = &"AlertLabel" if value < 0 else &"CashLabel"
	if flash:
		_cash_value.modulate.a = CASH_FLASH_ALPHA
		create_tween().tween_property(_cash_value, "modulate:a", 1.0, CASH_FLASH_SEC)


# --- ping ---

## "Host" on the host; on a client the latency to the host ("-- ms" if unknown), alert colour above the threshold.
func refresh_ping() -> void:
	var variation: StringName = &"MutedLabel"
	if bool(net.call(&"is_host")):
		_ping_label.text = tr(&"HUD_PING_HOST")
	else:
		var ms: int = int(net.call(&"get_ping_ms"))
		if ms < 0:
			_ping_label.text = tr(&"HUD_PING_UNKNOWN")
		else:
			_ping_label.text = tr(&"HUD_PING_MS") % ms
			if ms >= PING_WARN_MS:
				variation = &"AlertLabel"
	_ping_label.theme_type_variation = variation


# --- players ---

func refresh_players() -> void:
	_badges.clear()
	for row: Node in _player_list.get_children():
		_player_list.remove_child(row)
		row.queue_free()
	var players: Dictionary = game.call(&"players")
	var ids: Array = players.keys()
	ids.sort()
	var local_id: int = int(net.call(&"local_peer_id"))
	for i: int in ids.size():
		var peer_id: int = ids[i]
		var info: Dictionary = players[peer_id]
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = SWATCH_SIZE
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# S3: Game publishes a join slot, not a colour; colour comes from the slot (list order if no slot).
		var slot: int = int(info["slot"]) if typeof(info.get("slot")) == TYPE_INT else i
		swatch.color = ThemeTokens.PLAYER_COLORS[posmod(slot, ThemeTokens.PLAYER_COLORS.size())]
		var label := Label.new()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var player_name: String = _player_name(peer_id, info)
		label.text = tr(&"HUD_PLAYER_YOU") % player_name if peer_id == local_id else player_name
		row.add_child(swatch)
		row.add_child(label)
		var badge := Label.new()
		badge.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(badge)
		_badges[peer_id] = badge
		_player_list.add_child(row)
		# The team list stays narrow (covers little map, US-013): long names are ellipsised.
		var width: float = label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size(&"font_size")).x
		label.custom_minimum_size.x = minf(ceilf(width), PLAYER_NAME_MAX_WIDTH)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	refresh_status()
	_refresh_prompt()  # US-049: the crew count in the prep prompt


# --- session events ---

## Text of the EVENT_<KIND> key; `data` fields fill {name}-style placeholders. If `data` carries a player (`peer`), the name is added as {name} (unless `data` has `name`).
## If the key is missing the player sees generic text, not the raw event name, and the developer gets a warning.
func event_text(kind: StringName, data: Dictionary) -> String:
	var key: String = event_key(kind)
	if kind == VISION_EVENT and int(data.get(VISION_MODE_FIELD, MainMenu.VISION_OMNI)) == MainMenu.VISION_DIRECTIONAL:
		key = VISION_DIRECTIONAL_KEY
	var text: String = tr(key)
	if text == key:
		_warn_missing_text(key)
		return tr(&"EVENT_GENERIC")
	var fields: Dictionary = data.duplicate()
	if typeof(data.get(EVENT_PEER_FIELD)) == TYPE_INT and not fields.has(EVENT_NAME_FIELD):
		var peer_id: int = int(data[EVENT_PEER_FIELD])
		var players: Dictionary = game.call(&"players")
		var info: Dictionary = players.get(peer_id, {}) if typeof(players.get(peer_id)) == TYPE_DICTIONARY else {}
		fields[EVENT_NAME_FIELD] = _player_name(peer_id, info)
	if kind == HELD_EVENT:
		# IS-110: "X tutuldu! 6 sn — yanına git, ÇEK (E)": window in whole seconds, PULL key for the current device.
		var window: float = float(data.get(HELD_WINDOW_FIELD, 0.0))
		fields["seconds"] = ceili(maxf(window, 0.0))
		fields["key"] = UiInput.action_hint(INTERACT_ACTION)
	if kind == VISION_EVENT:
		var mode: int = int(data.get(VISION_MODE_FIELD, MainMenu.VISION_OMNI))
		fields[VISION_MODE_FIELD] = tr(str(MainMenu.VISION_KEYS.get(mode, MainMenu.VISION_KEYS[MainMenu.VISION_OMNI])))
	return text.format(fields) if not fields.is_empty() else text


## HUD text key of an event kind (S9): &"player_held" -> "EVENT_PLAYER_HELD"; kinds that break the pattern
## come from EVENT_KEY_OVERRIDES (US-039: &"owner_discover" -> "EVENT_OWNER_DISCOVERED").
static func event_key(kind: StringName) -> String:
	if EVENT_KEY_OVERRIDES.has(kind):
		return str(EVENT_KEY_OVERRIDES[kind])
	return EVENT_KEY_PREFIX + String(kind).to_upper()


## Player's display name (from the S3 players() record); "Player N" if there is no name.
func _player_name(peer_id: int, info: Dictionary) -> String:
	var player_name: String = str(info.get("name", "")).strip_edges().left(MainMenu.MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = tr(&"HUD_PLAYER_UNNAMED") % peer_id
	return player_name


func show_toast(text: String, seconds: float = TOAST_SECONDS) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"ToastPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.custom_minimum_size.x = TOAST_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	_toasts.add_child(panel)
	_toast_ttl[panel] = seconds
	_last_toast = panel
	while _toasts.get_child_count() > MAX_TOASTS:
		_remove_toast(_toasts.get_child(0) as Control)


## Whether an event gets a toast (S9 text): not silent and, for CONDITIONAL_EVENTS, its data field is true.
static func wants_toast(kind: StringName, data: Dictionary) -> bool:
	if kind in SILENT_EVENTS:
		return false
	if CONDITIONAL_EVENTS.has(kind):
		return data.get(str(CONDITIONAL_EVENTS[kind])) == true
	return true


func _on_session_event(kind: StringName, data: Dictionary) -> void:
	if team_status.apply_event(kind, data):
		refresh_status()
	if kind == RESCUED_EVENT or kind == CAUGHT_EVENT:
		_end_held_toast(data.get(EVENT_PEER_FIELD))
	if not wants_toast(kind, data):
		return
	if kind in SELF_ONLY_EVENTS and not _is_local_peer(data):
		return
	if kind in CLIENT_ONLY_EVENTS and bool(net.call(&"is_host")):
		return
	var seconds: float = toast_seconds(kind, data)
	if _is_local_peer(data) and SELF_EVENT_KEYS.has(kind):
		show_toast(tr(str(SELF_EVENT_KEYS[kind])), seconds)
	else:
		show_toast(event_text(kind, data), seconds)
	if kind == HELD_EVENT and typeof(data.get(EVENT_PEER_FIELD)) == TYPE_INT:
		_end_held_toast(data[EVENT_PEER_FIELD])
		_held_toasts[int(data[EVENT_PEER_FIELD])] = _last_toast
		_end_finished_held_toasts()  # a late notice for a player already caught goes at once


## Notice lifetime (US-023a): held = the event's hold window (6 s, repeat 3 s; TOAST_SECONDS if unknown), rescued =
## RESCUED_TOAST_SECONDS, else TOAST_SECONDS.
static func toast_seconds(kind: StringName, data: Dictionary) -> float:
	if kind == RESCUED_EVENT:
		return RESCUED_TOAST_SECONDS
	if kind == HELD_EVENT:
		var window: Variant = data.get(HELD_WINDOW_FIELD)
		if (typeof(window) == TYPE_FLOAT or typeof(window) == TYPE_INT) and float(window) > 0.0:
			return float(window)
	return TOAST_SECONDS


## Removes the "held" notice of `peer` (hold ended); nothing if it is already gone.
func _end_held_toast(peer: Variant) -> void:
	if typeof(peer) != TYPE_INT or not _held_toasts.has(int(peer)):
		return
	var panel: Control = _held_toasts[int(peer)] as Control
	_held_toasts.erase(int(peer))
	if is_instance_valid(panel) and _toast_ttl.has(panel):
		_remove_toast(panel)


## Whether a "held" notice of `peer` is on screen (test).
func has_held_toast(peer: int) -> bool:
	return _held_toasts.has(peer)


func _is_local_peer(data: Dictionary) -> bool:
	return typeof(data.get(EVENT_PEER_FIELD)) == TYPE_INT and int(data[EVENT_PEER_FIELD]) == int(net.call(&"local_peer_id"))


# --- crew status (IS-110, GB-12) ---

## Crew list badges ("Tutuldu 6", "Yakalandı", "Kaçtı") and the local player's big countdown from `team_status`.
func refresh_status() -> void:
	for peer_id: int in _badges:
		var badge: Label = _badges[peer_id]
		if not is_instance_valid(badge):
			continue
		var name_label: Label = badge.get_parent().get_child(1) as Label
		var state: int = team_status.badge(peer_id)
		badge.visible = state != TeamStatus.Badge.NONE
		name_label.theme_type_variation = &""
		match state:
			TeamStatus.Badge.HELD:
				badge.theme_type_variation = &"AlertLabel"
				badge.text = _held_text(&"HUD_STATUS_HELD", &"HUD_STATUS_HELD_NO_TIME", team_status.seconds_left(peer_id))
			TeamStatus.Badge.CAUGHT:
				badge.theme_type_variation = &"MutedLabel"
				badge.text = tr(&"HUD_STATUS_CAUGHT")
				name_label.theme_type_variation = &"MutedLabel"
			TeamStatus.Badge.ESCAPED:
				badge.theme_type_variation = &"EscapeBadgeLabel"
				badge.text = tr(&"HUD_STATUS_ESCAPED")
	var local_id: int = int(net.call(&"local_peer_id"))
	var held: bool = team_status.badge(local_id) == TeamStatus.Badge.HELD and not _heist_end.is_open()
	if held:
		_held_countdown_label.text = _held_text(&"HUD_HELD_COUNTDOWN", &"HUD_HELD_COUNTDOWN_NO_TIME",
			team_status.seconds_left(local_id))
	_held_countdown.visible = held


## "%d"-style text with the whole seconds left; the no-time key while the window is not known yet.
func _held_text(key: StringName, no_time_key: StringName, seconds: int) -> String:
	return tr(no_time_key) if seconds < 0 else tr(key) % seconds


func _on_heist_finished(result: Dictionary) -> void:
	team_status.apply_result(result)
	_end_finished_held_toasts()
	refresh_status()


## Local player's status (S7 addendum, US-008: `status_changed` + `hold_left()`); the event may arrive before or after it.
func _on_local_status_changed(state: int) -> void:
	var left: float = float(_player.call(&"hold_left")) if is_instance_valid(_player) and _player.has_method(&"hold_left") else -1.0
	if team_status.apply_status(int(net.call(&"local_peer_id")), state, left):
		refresh_status()
	_end_finished_held_toasts()


## US-023a: removes the "held" notices of players no longer held (status may arrive before the rescued/caught event).
func _end_finished_held_toasts() -> void:
	for peer: int in _held_toasts.keys():
		if team_status.badge(peer) != TeamStatus.Badge.HELD:
			_end_held_toast(peer)


func _tick_toasts(delta: float) -> void:
	for panel: Control in _toast_ttl.keys():
		var left: float = float(_toast_ttl[panel]) - delta
		if left <= 0.0:
			_remove_toast(panel)
		else:
			_toast_ttl[panel] = left
			panel.modulate.a = clampf(left / TOAST_FADE_SECONDS, 0.0, 1.0)


func _remove_toast(panel: Control) -> void:
	_toast_ttl.erase(panel)
	for peer: int in _held_toasts.keys():
		if _held_toasts[peer] == panel:
			_held_toasts.erase(peer)
	_toasts.remove_child(panel)
	panel.queue_free()


# --- interaction (S7 player signals) ---

## The local player's S7 signals; a signal the player lacks (old fixture) is skipped.
func _player_signals() -> Dictionary:
	return {
		&"interaction_target_changed": _on_interaction_target_changed,
		&"interaction_alt_target_changed": _on_interaction_alt_target_changed,
		&"interaction_started": _on_interaction_started,
		&"interaction_finished": _on_interaction_finished,
		&"status_changed": _on_local_status_changed,
	}


func _bind_player(player: Node) -> void:
	var handlers: Dictionary = _player_signals()
	if is_instance_valid(_player):
		for sig: StringName in handlers:
			if _player.has_signal(sig) and _player.is_connected(sig, handlers[sig]):
				_player.disconnect(sig, handlers[sig])
	_player = player
	_target_key = ""
	_alt_target_key = ""
	_interaction_running = false
	_interaction_linger = 0.0
	_interaction.hide()
	_refresh_prompt()
	_bind_hand(player)
	if player == null:
		return
	for sig: StringName in handlers:
		if player.has_signal(sig):
			player.connect(sig, handlers[sig])


## US-046 lite: "Elinde: Ekmek" centred just above the prompt (outside the top-corner coverage budget, US-013), from the local
## player's hand (`PlayerHand.changed`, S7 hand state).
func _bind_hand(player: Node) -> void:
	if is_instance_valid(_hand) and _hand.is_connected(&"changed", _on_hand_changed):
		_hand.disconnect(&"changed", _on_hand_changed)
	_hand = player.get_node_or_null(^"Status/Hand") if player != null else null
	if _hand == null:
		_on_hand_changed(&"", false)
		return
	_hand.connect(&"changed", _on_hand_changed)
	_on_hand_changed(_hand.get(&"item"), bool(_hand.get(&"paid")))


func _on_hand_changed(item: StringName, _paid: bool) -> void:
	_held_label.text = held_text(item)


## Held-item line text: "Elinde: Ekmek", or "Elinde: boş" with empty hands (product names via PRODUCT_NAME_<ID>).
func held_text(item: StringName) -> String:
	if item.is_empty():
		return tr(&"HUD_HELD_NONE")
	return tr(&"HUD_HELD_ITEM") % tr(StringName("PRODUCT_NAME_%s" % String(item).to_upper()))


func _make_held_label() -> Label:
	# Same panel style as the interaction prompt (HudPanel, opaque) so the line stays readable over the vision overlay.
	var panel := PanelContainer.new()
	panel.name = "HeldPanel"
	panel.theme_type_variation = &"HudPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.name = "HeldLabel"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	var layout := $Root/Frame/Layout as VBoxContainer
	layout.add_child(panel)
	layout.move_child(panel, ($Root/Frame/Layout/Prompt as Control).get_index())
	return label


func _on_interaction_target_changed(action_key: String) -> void:
	_target_key = action_key
	_refresh_prompt()


func _on_interaction_alt_target_changed(action_key: String) -> void:
	_alt_target_key = action_key
	_refresh_prompt()


## Prompt: "[key] action" while there is a target and no interaction in progress; the bar replaces it when an interaction starts.
## Two rows: E (interact) on top, Q (intimidate) below; a row without a target is hidden (IS-091).
func _refresh_prompt() -> void:
	var idle: bool = not _interaction.visible
	var main_now: bool = idle and _fill_prompt_row(_prompt_label, _target_key, INTERACT_ACTION)
	var alt_now: bool = idle and _fill_prompt_row(_prompt_alt_label, _alt_target_key, ALT_ACTION)
	_prompt_label.visible = main_now
	_prompt_alt_label.visible = alt_now
	_prompt.visible = main_now or alt_now
	_team_markers.rescue_prompt = main_now and _target_key == RESCUE_ACTION_KEY


## Fills one prompt row with "[key] action"; false if the key is empty (row will be hidden).
func _fill_prompt_row(label: Label, action_key: String, input_action: StringName) -> bool:
	if action_key.is_empty():
		return false
	if action_key == PREP_PROMPT_KEY:
		label.text = prep_prompt_text()  # US-049: no key hint, E does nothing yet
		return true
	var action: String = tr(action_key)
	var hint: String = UiInput.action_hint(input_action)
	label.text = action if hint.is_empty() else tr(&"HUD_PROMPT") % [hint, action]
	return true


func _on_interaction_started(action_key: String, duration: float) -> void:
	_interaction_label.text = prep_prompt_text() if action_key == PREP_PROMPT_KEY else tr(action_key)
	_interaction_label.theme_type_variation = &""
	_interaction_duration = maxf(duration, 0.0)
	_interaction_elapsed = 0.0
	_interaction_running = true
	_interaction_linger = 0.0
	_interaction_bar.value = 0.0 if _interaction_duration > 0.0 else 1.0
	_interaction.show()
	_refresh_prompt()


func _on_interaction_finished(success: bool) -> void:
	if not _interaction.visible:
		return
	_interaction_running = false
	if success:
		_interaction_bar.value = 1.0
	else:
		_interaction_label.text = tr(&"HUD_INTERACT_CANCELLED")
		_interaction_label.theme_type_variation = &"MutedLabel"
	_interaction_linger = INTERACTION_LINGER_SEC


func _tick_interaction(delta: float) -> void:
	if _interaction_running:
		if _interaction_duration > 0.0:
			_interaction_elapsed += delta
			_interaction_bar.value = clampf(_interaction_elapsed / _interaction_duration, 0.0, 1.0)
	elif _interaction_linger > 0.0:
		_interaction_linger -= delta
		if _interaction_linger <= 0.0:
			_interaction.hide()
			_refresh_prompt()


# --- job prep (US-049) ---

## "Crew gathering (n)": n = players in the session (the expected crew size is not known yet).
func prep_prompt_text() -> String:
	return tr(&"HUD_PREP_GATHERING") % (game.call(&"players") as Dictionary).size()


## Host: reminder toast every PREP_REMINDER_S of prep ("everyone ready? [E] Start at the start point").
func _tick_prep_reminder() -> void:
	if not is_instance_valid(game) or not is_instance_valid(net) or not game.has_method(&"heist_prep_s") 			or not bool(net.call(&"is_host")):
		return
	var prep_s: float = float(game.call(&"heist_prep_s"))
	if prep_s < 0.0 or prep_s < PREP_REMINDER_S * float(_prep_reminders + 1):
		return
	_prep_reminders += 1
	if not GameSettings.hints_enabled():
		return  # US-025: hints off (counter still advances: no burst when turned back on)
	var action: String = tr(&"INTERACT_HEIST_START")
	var hint: String = UiInput.action_hint(INTERACT_ACTION)
	show_toast(tr(&"HUD_PREP_REMINDER") % (action if hint.is_empty() else tr(&"HUD_PROMPT") % [hint, action]))


## IS-114 / KR-045: key of the prep line; empty = hidden (not in prep). The start point is the van (escape point).
## Host: at the start (its E prompt is "Start") -> "everyone here? [E] START" (same as the prompt, no contradiction); else "once the
## crew is at the van, [E] START". Client: anyone at the escape point -> "the job starts when the host presses START" (AC7: the
## escape countdown does not run in prep, which is correct, but has to read so); else "gather at the van".
## US-031a: at the start the host's line counts the crew ("HUD_PREP_START_ASK" n/m) or, everyone at the van, just "[E] START"
## ("HUD_PREP_START_READY"); the other lines get the "at the van n/m" prefix in `prep_line_text`.
static func prep_line_key(in_prep: bool, host: bool, at_escape: bool, at_start: bool = false, all_here: bool = false) -> String:
	if not in_prep:
		return ""
	if host:
		if at_start:
			return "HUD_PREP_START_READY" if all_here else "HUD_PREP_START_ASK"
		return "HUD_PREP_HOST"
	return "HUD_PREP_AT_ESCAPE" if at_escape else "HUD_PREP_CLIENT"


## US-031a: (n, m) = players at the van (escape zone, Game `escape_status`, local copy) / players in the session; n <= m.
func prep_crew_count() -> Vector2i:
	if not is_instance_valid(game):
		return Vector2i.ZERO
	var crew: int = (game.call(&"players") as Dictionary).size() if game.has_method(&"players") else 0
	var at_van: int = 0
	if game.has_method(&"escape_status"):
		at_van = int((game.call(&"escape_status") as Dictionary).get("in_zone", 0))
	return Vector2i(clampi(at_van, 0, crew), crew)


## US-031a: whether the whole crew is at the van (an empty session never is).
static func crew_all_here(count: Vector2i) -> bool:
	return count.y > 0 and count.x >= count.y


## IS-114: prep line text now (empty = hidden).
func prep_line_text() -> String:
	if not is_instance_valid(game) or not game.has_method(&"heist_prep_s"):
		return ""
	var in_prep: bool = float(game.call(&"heist_prep_s")) >= 0.0
	var count: Vector2i = prep_crew_count() if in_prep else Vector2i.ZERO
	var key: String = prep_line_key(in_prep, is_instance_valid(net) and bool(net.call(&"is_host")), count.x > 0,
		_target_key == START_ACTION_KEY, crew_all_here(count))
	var hint: String = UiInput.action_hint(INTERACT_ACTION)
	match key:
		"":
			return ""
		"HUD_PREP_START_ASK":
			return tr(key) % [count.x, count.y, hint]
		"HUD_PREP_START_READY":
			return tr(key) % hint
		"HUD_PREP_HOST":
			return tr(&"HUD_PREP_VAN_COUNT") % [count.x, count.y, tr(key) % hint]
	return tr(&"HUD_PREP_VAN_COUNT") % [count.x, count.y, tr(key)]


## US-031a: host, prep, the whole crew (at least 2) at the van -> one "crew complete" toast per level.
func _tick_crew_ready() -> void:
	if _crew_ready_shown or not is_instance_valid(game) or not is_instance_valid(net) or not bool(net.call(&"is_host")) \
			or not game.has_method(&"heist_prep_s") or float(game.call(&"heist_prep_s")) < 0.0:
		return
	var count: Vector2i = prep_crew_count()
	if count.y >= 2 and crew_all_here(count):
		_crew_ready_shown = true
		show_toast(tr(&"HUD_PREP_CREW_READY"))


## IS-114: the permanent prep line (not a toast) under the escape panel.
func refresh_prep_line() -> void:
	var text: String = prep_line_text()
	_prep_label.text = text
	_prep_panel.visible = not text.is_empty()


## IS-114: the prep line label (tests).
func prep_label() -> Label:
	return _prep_label


## IS-114: the start marker (tests).
func start_marker() -> HeistStartMarker:
	return _start_marker


func _make_prep_line() -> void:
	_prep_panel = PanelContainer.new()
	_prep_panel.name = "PrepPanel"
	_prep_panel.theme_type_variation = &"HudChip"
	_prep_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prep_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prep_panel.visible = false
	_prep_label = Label.new()
	_prep_label.name = "PrepLabel"
	_prep_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_prep_label.theme_type_variation = &"StartLabel"
	_prep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prep_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prep_panel.add_child(_prep_label)
	var top: Control = _escape_panel.get_parent() as Control
	top.add_child(_prep_panel)
	top.move_child(_prep_panel, _escape_panel.get_index() + 1)


func _make_start_marker(blocks: Array[Control]) -> void:
	_start_marker = HeistStartMarker.new()
	_start_marker.name = "StartMarker"
	_start_marker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_start_marker)
	_root.move_child(_start_marker, _escape_arrow.get_index() + 1)
	_start_marker.avoid = blocks
	_start_marker.arrow_enabled = is_instance_valid(net) and bool(net.call(&"is_host"))
	_start_marker.bind(game)


## US-052: in-session heat lines (hot neighbourhood, recognised players) as toasts; nothing in a cool session.
func show_heat_notice() -> void:
	for line: String in HeatNotice.lines(game, self):
		show_toast(line)


# --- leaving the session ---

func _on_leave_requested() -> void:
	_leaving = true
	net.call(&"leave")
	_open_main_menu(&"")


func _on_host_disconnected() -> void:
	_lost_session(&"MENU_ERROR_HOST_DISCONNECTED")


## If a client's level loaded before the handshake finished and the connection cannot be made (the main menu has been removed).
func _on_connection_failed() -> void:
	_lost_session(&"MENU_ERROR_CONNECTION_FAILED")


## Session ended externally: returns once to the main menu with an error (no error on one's own leave).
func _lost_session(error_key: StringName) -> void:
	if _leaving:
		return
	_leaving = true
	_open_main_menu(error_key)


func _open_main_menu(error_key: StringName) -> void:
	if menu_override.is_valid():
		menu_override.call(error_key)
	else:
		MainMenu.open(get_tree(), error_key)


## Reports a missing text key to the developer (the player does not see it).
func _warn_missing_text(key: String) -> void:
	if warning_override.is_valid():
		warning_override.call(key)
	else:
		push_warning("Hud: metin anahtarı yok: %s (i18n/texts.csv)" % key)
