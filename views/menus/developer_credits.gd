extends ColorRect

signal closed

const Art := preload("res://views/ui/ui_art.gd")
const Motion := preload("res://views/ui/panel_motion.gd")
const NICKNAME_FONT := preload("res://views/menus/credits_nickname_font.tres")
const CONTRIBUTORS := [
	["主策划", "BirdCO3"],
	["玩法设计", "Ykele（羽毛笔厨）"],
	["叙事策划", "voyager two"],
	["程序", "鸢尾 · 博玉"],
	["测试", "仙人球之恋EcactusL"],
	["游戏文案", "馄饨顿顿炖混沌 · 擩嚌"],
	["UI设计", "仙_Yoyo"],
	["人物设计", "炭烤蛋黄酥"],
	["场景设计", "猫眼螺Murex · 镜花水月琉璃白"],
	["贴图绘制", "镜花水月琉璃白"],
]

@onready var _panel: PanelContainer = $Center/Panel
@onready var _roster: GridContainer = %Roster
@onready var _close: Button = %CloseCredits


func _ready() -> void:
	Art.panel(_panel, "popup/surface/frame", 56, Vector4(32, 20, 32, 25))
	Art.badge(_close, "new_hud/surface/close")
	_close.pressed.connect(closed.emit)
	for entry: Array in CONTRIBUTORS:
		var role := Label.new()
		role.text = entry[0]
		role.custom_minimum_size = Vector2(150, 16)
		role.add_theme_color_override(&"font_color", Color("#684833"))
		_roster.add_child(role)
		var nickname := Label.new()
		nickname.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nickname.text = entry[1]
		nickname.add_theme_font_override(&"font", NICKNAME_FONT)
		nickname.add_theme_color_override(&"font_color", Art.INK)
		nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_roster.add_child(nickname)
	Motion.reveal(_panel)
	_close.grab_focus()


func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		closed.emit()
		return true
	return event.is_action(&"gameplay_operate") or event.is_action(&"shift_world")
