class_name PauseMenu
extends Control
## Pause menu (US-003 AC3): Resume / Leave. The tree keeps running online; this is only an overlay that blocks gameplay input
## (UiInput.is_gameplay_input_blocked, S5). Open/close (Esc / gamepad B or Start) and the leave flow live in the HUD (ui/hud.gd).
## US-026: the host sees the invite address section (InvitePanel, Copy); clients do not.
## US-025: "Settings" opens the shared settings screen (SettingsMenu) over the card; closing it returns focus to the Settings button.
## The note line is a hint: hidden while hints are off (GameSettings).
## US-031a: "Controls" opens a separate sub-panel (ControlsPanel: 6 rows, keyboard | gamepad); Back / ui_cancel returns to the card.
## Card order: Resume -> Settings | Controls (one row) -> Leave; focus chain Resume -> Settings -> Controls -> Leave.
## IS-043 (KR-049): the first row is "Report a problem (F8)" (`report_requested`; the HUD hands it to IssueReporter, which uses
## the frame held when the menu opened); the menu stays open and focus stays on the button. Opening still focuses Resume. To keep
## 720p room the hint line hides while the host's invite address list is open (the densest card).

## "Leave" was chosen.
signal leave_requested()
## IS-043: "Report a problem (F8)" was chosen.
signal report_requested()

## US-025: player font scale cap of the card; with the host invite list open it fills 1280x720 at 100%, so then INVITE_MAX_FONT_SCALE
## (the settings overlay has its own theme root and scales fully).
const MAX_FONT_SCALE := 1.25
const INVITE_MAX_FONT_SCALE := 1.0

## Host check read from here (S1 is_host); tests swap in a fake.
var net: Object = Net

@onready var _report_button: Button = %ReportButton
@onready var _resume_button: Button = %ResumeButton
@onready var _leave_button: Button = %LeaveButton
@onready var _settings_button: Button = %SettingsButton
@onready var _settings: SettingsMenu = %Settings
@onready var _center: Control = %Center
@onready var _note: Label = %Note
@onready var _invite: InvitePanel = %Invite
@onready var _controls_button: Button = %ControlsButton
@onready var _controls: ControlsPanel = %Controls
@onready var _card: Control = $Center


func _ready() -> void:
	ThemeTokens.apply(self, MAX_FONT_SCALE)
	UiSfx.wire_buttons(self)
	hide()
	UiInput.block_gameplay_while_visible(self)
	_report_button.pressed.connect(func() -> void: report_requested.emit())
	_resume_button.pressed.connect(close)
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())
	_settings_button.pressed.connect(open_settings)
	_settings.closed.connect(_on_settings_closed)
	_controls_button.pressed.connect(show_controls.bind(true))
	_controls.back_requested.connect(show_controls.bind(false))
	_invite.focus_layout_changed.connect(_setup_focus)
	_invite.focus_layout_changed.connect(_refresh_note)
	_invite.hide()
	_setup_focus()


func open() -> void:
	_invite.visible = bool(net.call(&"is_host"))
	if _invite.visible:
		_invite.port = ConnectInfo.session_port(Args.port)
		_invite.refresh()
	ThemeTokens.apply(self, INVITE_MAX_FONT_SCALE if _invite.visible else MAX_FONT_SCALE)
	_refresh_note()
	_setup_focus()
	show_controls(false, false)
	show()
	_resume_button.grab_focus()


func close() -> void:
	if not visible:
		return
	if _settings.is_open():
		_settings.close()
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	show_controls(false, false)
	hide()


## Hint line: on when hints are on, except while the host's invite list is open (IS-043: room for the report row at 720p).
func _refresh_note() -> void:
	_note.visible = GameSettings.hints_enabled() and not (_invite.visible and _invite.is_list_open())


func is_open() -> bool:
	return visible


func settings() -> SettingsMenu:
	return _settings


func open_settings() -> void:
	_center.hide()
	_settings.open()


func _on_settings_closed() -> void:
	_center.show()
	_refresh_note()
	if visible:
		_settings_button.grab_focus()


## US-031a: shows the Controls sub-panel (`on`) or the menu card; `refocus` moves focus to Back / the Controls button.
func show_controls(on: bool, refocus: bool = true) -> void:
	_controls.visible = on
	_card.visible = not on
	if refocus and visible:
		(_controls.focus_control() if on else _controls_button).grab_focus()


func is_controls_open() -> bool:
	return _controls.visible


## ui_cancel (gamepad B / Esc) on the Controls sub-panel goes back to the card instead of closing the menu (the HUD handles the rest).
func _unhandled_input(event: InputEvent) -> void:
	if visible and _controls.visible and event.is_action_pressed(&"ui_cancel", false, true):
		show_controls(false)
		get_viewport().set_input_as_handled()


## Focus ring: (invite section, host only) -> Report -> Resume -> Settings -> Controls -> Leave.
func _setup_focus() -> void:
	var order: Array[Control] = []
	if _invite.visible:
		order.append_array(_invite.focus_controls())
	order.append_array([_report_button, _resume_button, _settings_button, _controls_button, _leave_button] as Array[Control])
	# Settings | Controls share one row (720p room with the host invite list); left/right moves between them too.
	UiInput.link(_settings_button, SIDE_RIGHT, _controls_button)
	UiInput.link(_controls_button, SIDE_LEFT, _settings_button)
	UiInput.vertical(order)
	UiInput.tab_ring(order)
