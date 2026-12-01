extends Control

const Art := preload("res://views/ui/ui_art.gd")
const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const PREVIEW_LIGHT := preload("res://views/menus/world_preview.gdshader")

@onready var _new_game: Button = %NewGame
@onready var _continue_game: Button = %ContinueGame
@onready var _replace_save: ConfirmationPanel = %ReplaceSave


func _ready() -> void:
	_light_preview($Layout/WorldPreview/Surface, false)
	_light_preview($Layout/WorldPreview/Inner, true)
	for button: Button in [_new_game, _continue_game, %Settings]:
		Art.button_family(button, "home/button_", 0, Vector4.ZERO)
		Art.button_text(button, Color("#fff1c7"), Color("#c6b7a5"))
	_new_game.pressed.connect(_request_new_game)
	_continue_game.pressed.connect(_continue_from_save)
	%Settings.pressed.connect(MenuSystem.open_settings.bind(self))
	_replace_save.confirmed.connect(_confirm_replace_save)
	_replace_save.cancelled.connect(_cancel_replace_save)
	_continue_game.disabled = not GameSession.has_save()
	var initial_button := _new_game if _continue_game.disabled else _continue_game
	initial_button.grab_focus()


func _light_preview(preview: TextureRect, inner: bool) -> void:
	var material := ShaderMaterial.new()
	material.shader = PREVIEW_LIGHT
	material.set_shader_parameter(&"is_inner", inner)
	preview.material = material


func _request_new_game() -> void:
	if SceneRouter.is_changing_scene():
		return
	GameAudio.play(&"click")
	if GameSession.has_save():
		_replace_save.present(false, "开始新游戏", "新游戏的手动存档和章节存档会覆盖原有进度。", "开始新游戏", "取消")
	else:
		GameSession.start_new_game()


func _confirm_replace_save() -> void:
	_replace_save.hide()
	GameSession.start_new_game()


func _cancel_replace_save() -> void:
	_replace_save.hide()
	_new_game.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _replace_save.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_replace_save()


func _continue_from_save() -> void:
	GameAudio.play(&"click")
	var result := GameSession.load_game()
	if not result["ok"]:
		_continue_game.disabled = not GameSession.has_save()
		%LoadStatus.text = "当前无法读取存档，请重试。" if not _continue_game.disabled else "没有可用存档。"
