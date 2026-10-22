class_name IssueReporter
extends CanvasLayer
## "Sorun bildir" UI side (IS-043, Ö3; KR-049 Fable conditions; test-3 protokolü §A, §H.4). One instance under the root for the
## whole process (main.gd `attach`), so it outlives scene changes: F8 (`report_issue` action) works on every screen — main menu,
## prep, job, job end, pause, settings — without opening a menu; it never pauses the game, takes focus or opens a folder.
## - Screenshot first: the last drawn frame, before any new notice. While the pause menu is open the frame held when it opened is used
##   (`hold_frame` / `release_frame`, HUD), so the package shows the game, not the menu. Headless: no image.
## - The package itself is Game's (S3 addendum `report_issue`: zip beside the executable, written off the main thread); this node
##   adds the player settings and main.gd's extras (fog shader) to system.json.
## - Feedback: a NOTICE_SEC line bottom right on its own layer above the HUD ("Report saved: <name>" / "Couldn't save the report"),
##   NOTICE_WIDTH wide (a long file name wraps), above the main menu's build label; mouse passes through.

const ACTION := &"report_issue"
const LAYER := 120
const NOTICE_SEC := 2.0
## The package fell back to user://reports (exe directory not writable): full path, shown longer.
const NOTICE_ELSEWHERE_SEC := 4.0
const NOTICE_MARGIN := 20
## Bottom gap: clears the main menu's build label (bottom right, 20 px).
const NOTICE_BOTTOM := 56
const NOTICE_WIDTH := 360.0
## Process frames waited after hiding a still-visible notice before the shot (one full draw in between).
const CLEAR_FRAMES := 2
const SOURCE_KEY := &"key"
const SOURCE_PAUSE := &"pause"
const SOURCE_UNCLEAN := &"unclean"
const SETTINGS_KEY := "settings"
## Same font cap as the HUD (the notice sits over it).
const MAX_FONT_SCALE := 1.25

static var _active: IssueReporter = null

## Contract object (tests swap in a fake).
var game: Object = Game
## Extra system.json fields: key -> Callable () -> Variant (main.gd: fog_shader).
var system_extra: Dictionary = {}
## Whether a screenshot can be taken (headless: none).
var capture_enabled: bool = DisplayServer.get_name() != "headless"

var _held_frame: Image = null
## Waiting for an old notice to leave the screen before the shot.
var _preparing: bool = false
var _notice_left: float = 0.0
var _notice: PanelContainer = null
var _notice_label: Label = null


## The reporter attached for this process (null in unit tests / before main runs).
static func active() -> IssueReporter:
	return _active if is_instance_valid(_active) else null


## main.gd: builds the reporter and adds it under `root` (deferred: the root is busy while main readies).
static func attach(root: Node, extra: Dictionary) -> IssueReporter:
	var reporter := IssueReporter.new()
	reporter.name = "IssueReporter"
	reporter.system_extra = extra
	root.add_child.call_deferred(reporter)
	return reporter


func _enter_tree() -> void:
	_active = self


func _exit_tree() -> void:
	if _active == self:
		_active = null


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_notice()
	game.connect(&"issue_reported", _on_issue_reported)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION, false, true):
		get_viewport().set_input_as_handled()
		report(SOURCE_KEY)


func _process(delta: float) -> void:
	advance(delta)


## Notice timer (tests call it directly).
func advance(delta: float) -> void:
	if _notice_left <= 0.0:
		return
	_notice_left -= delta
	if _notice_left <= 0.0:
		_notice.hide()


## Starts a package (F8, the pause menu, "Pack the log"): screenshot of the last drawn frame (or the held one), then Game writes
## the zip. Ignored while one is being prepared or written. The frame is read at once — never waiting on a draw signal (a
## minimised window does not draw; the package must not hang). Only while an earlier notice is still showing it is hidden first
## and the shot taken CLEAR_FRAMES process frames later (process frames always come).
func report(source: StringName = SOURCE_KEY) -> void:
	if _preparing or bool(game.call(&"is_reporting")):
		return
	var image: Image = null
	if source != SOURCE_UNCLEAN:
		if _held_frame != null:
			image = _held_frame
		else:
			if _notice.visible and capture_enabled:
				_preparing = true
				_notice.hide()
				for i: int in CLEAR_FRAMES:
					await get_tree().process_frame
				_preparing = false
			image = capture_frame()
	game.call(&"report_issue", source, image, extras())


## system.json extras: player settings + main.gd's providers.
func extras() -> Dictionary:
	var out: Dictionary = {SETTINGS_KEY: settings_snapshot()}
	for key: Variant in system_extra:
		out[key] = system_extra[key]
	return out


## Root viewport image of the last drawn frame (null headless / minimised / empty).
func capture_frame() -> Image:
	if not capture_enabled or not DisplayServer.window_can_draw():
		return null
	var image: Image = get_viewport().get_texture().get_image()
	return image if image != null and not image.is_empty() else null


## HUD: keep the frame drawn before the pause menu opened; packages made while it is open use it.
func hold_frame() -> void:
	_held_frame = capture_frame()


func release_frame() -> void:
	_held_frame = null


func has_held_frame() -> bool:
	return _held_frame != null


## Visible notice text ("" when hidden).
func notice_text() -> String:
	return _notice_label.text if _notice.visible else ""


func notice() -> Control:
	return _notice


## Player settings (US-025 GameSettings), every key.
static func settings_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in GameSettings.defaults():
		out[str(key)] = GameSettings.get_value(str(key))
	return out


func _on_issue_reported(path: String) -> void:
	if path.is_empty():
		_show_notice(tr(&"HUD_REPORT_FAILED"))
	elif game.has_method(&"is_fallback_report") and bool(game.call(&"is_fallback_report", path)):
		# Fable: not beside the exe -> say so with the full path, longer.
		_show_notice(tr(&"HUD_REPORT_SAVED_ELSEWHERE") % ProjectSettings.globalize_path(path), NOTICE_ELSEWHERE_SEC)
	else:
		_show_notice(tr(&"HUD_REPORT_SAVED") % path.get_file())


func _build_notice() -> void:
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	ThemeTokens.apply(root, MAX_FONT_SCALE)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_top", "margin_right"]:
		margin.add_theme_constant_override(side, NOTICE_MARGIN)
	margin.add_theme_constant_override("margin_bottom", NOTICE_BOTTOM)
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)
	_notice = PanelContainer.new()
	_notice.name = "Notice"
	_notice.theme_type_variation = &"ToastPanel"
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(_notice)
	_notice_label = Label.new()
	_notice_label.name = "NoticeLabel"
	_notice_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_notice_label.custom_minimum_size.x = NOTICE_WIDTH
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_child(_notice_label)
	_notice.hide()


func _show_notice(text: String, seconds: float = NOTICE_SEC) -> void:
	_notice_label.text = text
	_notice.show()
	_notice_left = seconds
