extends ColorRect

signal confirmed
signal cancelled

const Art := preload("res://views/ui/ui_art.gd")
const Motion := preload("res://views/ui/panel_motion.gd")

@onready var _panel: PanelContainer = $Center/Panel
@onready var _heading: Label = %Heading
@onready var _message: Label = %Message
@onready var _confirm: Button = %Confirm
@onready var _cancel: Button = %Cancel
@onready var _close: Button = %Close


func _ready() -> void:
	_confirm.pressed.connect(confirmed.emit)
	_cancel.pressed.connect(cancelled.emit)
	_close.pressed.connect(cancelled.emit)
	var buttons: Array[Button] = [_close, _cancel, _confirm]
	for index in buttons.size():
		var button := buttons[index]
		var next := button.get_path_to(buttons[(index + 1) % buttons.size()])
		var previous := button.get_path_to(buttons[posmod(index - 1, buttons.size())])
		button.focus_next = next
		button.focus_previous = previous
		button.focus_neighbor_left = previous
		button.focus_neighbor_right = next
		button.focus_neighbor_top = button.get_path_to(_close if button != _close else _cancel)
		button.focus_neighbor_bottom = button.get_path_to(_cancel if button == _close else _close)


func present(inner: bool, heading: String, message: String, confirm_text: String, cancel_text: String) -> void:
	var folder := Art.world_folder(inner)
	var art := "popup/" + folder + "/"
	var hud := "new_hud/" + folder + "/"
	var text_colour := Art.INNER_LIGHT if inner else Art.INK
	Art.panel(_panel, hud + "popup_panel", 13, Vector4(24, 15, 21, 16))
	Art.button(_confirm, [art + "light-normal", art + "light-pressed", art + "light-pressed"], 4, Vector4(9, 3, 9, 3))
	Art.button(_cancel, [art + "dark-normal", art + "dark-pressed", art + "dark-pressed"], 4, Vector4(9, 3, 9, 3))
	Art.badge(_close, hud + "close", inner)
	Art.button_text(_confirm, Art.INK)
	Art.button_text(_cancel, Art.INNER_LIGHT if inner else Art.TEXT_LIGHT)
	Art.button_focus(_confirm, inner)
	Art.button_focus(_cancel, inner)
	_heading.add_theme_color_override(&"font_color", text_colour)
	_message.add_theme_color_override(&"font_color", text_colour)
	_heading.text = heading
	_message.text = message
	_confirm.text = confirm_text
	_cancel.text = cancel_text
	show()
	Motion.reveal(_panel)
	_cancel.grab_focus()
