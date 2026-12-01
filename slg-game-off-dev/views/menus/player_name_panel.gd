extends ColorRect

signal confirmed(player_name: String)
signal cancelled

const Art := preload("res://views/ui/ui_art.gd")
const Motion := preload("res://views/ui/panel_motion.gd")

@onready var _panel: PanelContainer = $Center/Panel
@onready var _name_input: LineEdit = %NameInput
@onready var _message: Label = %Message
@onready var _confirm: Button = %Confirm
@onready var _cancel: Button = %Cancel
@onready var _close: Button = %Close


func _ready() -> void:
	Art.panel(_panel, "new_hud/surface/popup_panel", 13, Vector4(24, 15, 21, 16))
	Art.badge(_close, "new_hud/surface/close", false)
	Art.button(_confirm, ["popup/surface/light-normal", "popup/surface/light-pressed"], 4, Vector4(9, 3, 9, 3))
	Art.button(_cancel, ["popup/surface/dark-normal", "popup/surface/dark-pressed"], 4, Vector4(9, 3, 9, 3))
	Art.button_text(_confirm, Art.INK, Color("#625b4a"))
	Art.button_text(_cancel, Art.TEXT_LIGHT)
	Art.button_focus(_confirm, false)
	Art.button_focus(_cancel, false)
	_name_input.max_length = GameSession.MAX_PLAYER_NAME_LENGTH
	_name_input.text_changed.connect(_update_name)
	_name_input.text_submitted.connect(_submit)
	_confirm.pressed.connect(func() -> void: _submit(_name_input.text))
	_cancel.pressed.connect(cancelled.emit)
	_close.pressed.connect(cancelled.emit)
	_update_name("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_name(_name_input.text)


func present() -> void:
	Motion.reveal(_panel)
	_name_input.grab_focus()


func handle_input(event: InputEvent) -> bool:
	if not event.is_action_pressed(&"ui_cancel"):
		return false
	if _name_input.has_ime_text():
		return false
	cancelled.emit()
	return true


func _update_name(raw_name: String) -> void:
	_confirm.disabled = GameSession.normalized_player_name(raw_name).is_empty()
	_confirm.focus_mode = Control.FOCUS_NONE if _confirm.disabled else Control.FOCUS_ALL
	_cancel.focus_next = _cancel.get_path_to(_close if _confirm.disabled else _confirm)
	_close.focus_previous = _close.get_path_to(_cancel if _confirm.disabled else _confirm)
	_message.text = tr("请输入 1–%d 个字符。") % GameSession.MAX_PLAYER_NAME_LENGTH
	if _confirm.disabled and not raw_name.is_empty():
		_message.text = "请输入有效的名字，避免使用空白或控制字符。"


func _submit(raw_name: String) -> void:
	var player_name := GameSession.normalized_player_name(raw_name)
	if not player_name.is_empty():
		confirmed.emit(player_name)
