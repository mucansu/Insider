class_name PauseMenu
extends Control
## Pause menu (US-003 AC3): Resume / Leave. The tree keeps running online; this is only an overlay that blocks gameplay input
## (UiInput.is_gameplay_input_blocked, S5). Open/close (Esc / gamepad B or Start) and the leave flow live in the HUD (ui/hud.gd).
## US-026: the host sees the invite address section (InvitePanel, Copy); clients do not.
## US-031a: "Controls" opens a separate sub-panel (ControlsPanel: 6 rows, keyboard | gamepad); Back / ui_cancel returns to the card.

## "Leave" was chosen.
signal leave_requested()

## Host check read from here (S1 is_host); tests swap in a fake.
var net: Object = Net

@onready var _resume_button: Button = %ResumeButton
@onready var _leave_button: Button = %LeaveButton
@onready var _invite: InvitePanel = %Invite
@onready var _controls_button: Button = %ControlsButton
@onready var _controls: ControlsPanel = %Controls
@onready var _card: Control = $Center


func _ready() -> void:
	ThemeTokens.apply(self)
	UiSfx.wire_buttons(self)
	hide()
	UiInput.block_gameplay_while_visible(self)
	_resume_button.pressed.connect(close)
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())
	_controls_button.pressed.connect(show_controls.bind(true))
	_controls.back_requested.connect(show_controls.bind(false))
	_invite.focus_layout_changed.connect(_setup_focus)
	_invite.hide()
	_setup_focus()


func open() -> void:
	_invite.visible = bool(net.call(&"is_host"))
	if _invite.visible:
		_invite.port = ConnectInfo.session_port(Args.port)
		_invite.refresh()
	_setup_focus()
	show_controls(false, false)
	show()
	_resume_button.grab_focus()


func close() -> void:
	if not visible:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	show_controls(false, false)
	hide()


func is_open() -> bool:
	return visible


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


## Focus ring: (invite section, host only) -> Resume -> Controls -> Leave.
func _setup_focus() -> void:
	var order: Array[Control] = []
	if _invite.visible:
		order.append_array(_invite.focus_controls())
	order.append_array([_resume_button, _controls_button, _leave_button] as Array[Control])
	UiInput.vertical(order)
	UiInput.tab_ring(order)
