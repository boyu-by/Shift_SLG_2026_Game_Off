extends Control

const Art := preload("res://views/ui/ui_art.gd")
const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const DeveloperCredits := preload("res://views/menus/developer_credits.gd")
const DEVELOPER_CREDITS := preload("res://views/menus/developer_credits.tscn")
const PlayerNamePanel := preload("res://views/menus/player_name_panel.gd")
const PLAYER_NAME_PANEL := preload("res://views/menus/player_name_panel.tscn")
const PREVIEW_LIGHT := preload("res://views/menus/world_preview.gdshader")
const TITLE_CHINESE := preload("res://assets/art/ui/home/shift_title_cn.png")
const TITLE_ENGLISH := preload("res://assets/art/ui/home/shift_title_en.png")

@onready var _title: TextureRect = $Layout/MenuFrame/Title
@onready var _new_game: Button = %NewGame
@onready var _continue_game: Button = %ContinueGame
@onready var _replace_save: ConfirmationPanel = %ReplaceSave

var _name_panel: PlayerNamePanel


func _ready() -> void:
	GameAudio.update_music(scene_file_path, false)
	_refresh_title()
	_light_preview($Layout/WorldPreview/Surface, false)
	_light_preview($Layout/WorldPreview/Inner, true)
	for button: Button in [_new_game, _continue_game, %Settings, %DeveloperCredits]:
		Art.button_family(button, "home/button_", 0, Vector4.ZERO)
		Art.button_text(button, Color("#fff1c7"), Color("#c6b7a5"))
	_new_game.pressed.connect(_request_new_game)
	_continue_game.pressed.connect(_continue_from_save)
	%Settings.pressed.connect(MenuSystem.open_settings.bind(self))
	%DeveloperCredits.pressed.connect(_open_developer_credits)
	_replace_save.confirmed.connect(_confirm_replace_save)
	_replace_save.cancelled.connect(_cancel_replace_save)
	_refresh_continue_availability()
	var initial_button := _new_game if _continue_game.disabled else _continue_game
	initial_button.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_title()


func _refresh_title() -> void:
	var english := TranslationServer.get_locale().begins_with("en")
	_title.texture = TITLE_ENGLISH if english else TITLE_CHINESE
	%LoadStatus.add_theme_font_size_override("font_size", 10 if english else 12)


func _refresh_continue_availability() -> void:
	_continue_game.disabled = not GameSession.has_save()
	_set_home_focus_enabled(not _replace_save.visible)


func _light_preview(preview: TextureRect, inner: bool) -> void:
	var material := ShaderMaterial.new()
	material.shader = PREVIEW_LIGHT
	material.set_shader_parameter(&"is_inner", inner)
	preview.material = material


func _open_developer_credits() -> void:
	if SceneRouter.is_changing_scene() or UIManager.has_modal() or _replace_save.visible:
		return
	GameAudio.play(&"click")
	var credits := DEVELOPER_CREDITS.instantiate() as DeveloperCredits
	credits.closed.connect(_close_developer_credits.bind(credits))
	UIManager.mount_modal(credits, credits.handle_input)


func _close_developer_credits(credits: DeveloperCredits) -> void:
	UIManager.unmount_modal(credits)
	credits.queue_free()


func _request_new_game() -> void:
	if SceneRouter.is_changing_scene() or UIManager.has_modal():
		return
	GameAudio.play(&"click")
	if GameSession.has_save():
		_set_home_focus_enabled(false)
		_replace_save.present(false, "开始新游戏", "新游戏的手动存档和章节存档会覆盖原有进度。", "开始新游戏", "取消")
	else:
		_ask_player_name()


func _confirm_replace_save() -> void:
	_replace_save.hide()
	_ask_player_name()


func _ask_player_name() -> void:
	_name_panel = PLAYER_NAME_PANEL.instantiate() as PlayerNamePanel
	_name_panel.confirmed.connect(_start_named_game)
	_name_panel.cancelled.connect(_cancel_player_name)
	UIManager.mount_modal(_name_panel, _name_panel.handle_input)
	_name_panel.present()


func _start_named_game(player_name: String) -> void:
	_close_name_panel()
	GameSession.start_new_game(player_name)


func _cancel_player_name() -> void:
	_close_name_panel()
	_set_home_focus_enabled(true)
	_new_game.grab_focus()


func _close_name_panel() -> void:
	UIManager.unmount_modal(_name_panel)
	_name_panel.queue_free()
	_name_panel = null


func _cancel_replace_save() -> void:
	_replace_save.hide()
	_set_home_focus_enabled(true)
	_new_game.grab_focus()


func _set_home_focus_enabled(enabled: bool) -> void:
	for button: Button in [_new_game, _continue_game, %Settings, %DeveloperCredits]:
		button.focus_mode = Control.FOCUS_ALL if enabled and not button.disabled else Control.FOCUS_NONE


func _unhandled_input(event: InputEvent) -> void:
	if _replace_save.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_replace_save()


func _continue_from_save() -> void:
	GameAudio.play(&"click")
	var result := GameSession.load_game()
	if not result["ok"]:
		_refresh_continue_availability()
		%LoadStatus.text = "当前无法读取存档，请重试。" if not _continue_game.disabled else "没有可用存档。"
		if _continue_game.disabled:
			_new_game.grab_focus()
