extends Node

const PAUSE_MENU_PATH := "res://views/menus/pause_menu.tscn"
const SETTINGS_MENU_PATH := "res://views/menus/settings_menu.tscn"
const DAY_TITLE_PATH := "res://views/menus/day_title.tscn"
const Art := preload("res://views/ui/ui_art.gd")
const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const CONFIRMATION_PATH := "res://views/ui/confirmation_panel.tscn"
const GameSettings := preload("res://app/game_settings.gd")
const SettingsMenu := preload("res://views/menus/settings_menu.gd")
const PAUSE_BUTTON_ART := [
	["%ResumeGame", "wide", "resume", Vector2(65, 16), "继续游戏"],
	["%Settings", "wide", "settings", Vector2(33, 16), "设置"],
	["%SaveButton", "half", "save", Vector2(33, 17), "保存"],
	["%LoadButton", "half", "load", Vector2(32, 16), "读取"],
	["%ReturnHome", "wide", "home", Vector2(65, 16), "返回首页"],
]

var _pause_menu: Control
var _settings_menu: SettingsMenu
var _menu_before_settings: Control
var _focus_before_pause: Control
var _focus_before_settings: Control
var _returning_home := false
var _day_title: Control
var _day_end_confirmation: ConfirmationPanel
var _day_end_focus: Control
var _settings := GameSettings.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings.restore(get_tree().root)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and DisplayServer.get_name() != "headless":
		_settings.save()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_pause_menu):
		_refresh_pause_language()


func open_settings(source_menu: Control) -> void:
	if _settings_menu != null or _returning_home:
		return

	_focus_before_settings = get_viewport().gui_get_focus_owner()
	_menu_before_settings = source_menu
	source_menu.hide()
	_settings_menu = (load(SETTINGS_MENU_PATH) as PackedScene).instantiate() as SettingsMenu
	_settings_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_settings_menu.closed.connect(_close_settings)
	UIManager.mount_modal(_settings_menu, Callable())
	_settings_menu.setup(_settings, SceneRouter.current_world == SceneRouter.World.INNER and SceneRouter.is_in_game())


func open_pause() -> void:
	if _pause_menu != null or _settings_menu != null:
		return
	if not get_tree().paused and not UIManager.has_modal() and SceneRouter.is_in_game() and not SceneRouter.is_changing_scene():
		_open_pause_menu()


func open_day_end() -> void:
	if get_tree().paused or UIManager.has_modal() or SceneRouter.is_changing_scene() or not SceneRouter.is_in_game():
		return
	if GameSession.day_end_task() == &"":
		return

	_day_end_focus = get_viewport().gui_get_focus_owner()
	_day_end_confirmation = (load(CONFIRMATION_PATH) as PackedScene).instantiate() as ConfirmationPanel
	_day_end_confirmation.cancelled.connect(_close_day_end)
	_day_end_confirmation.confirmed.connect(_confirm_day_end)
	UIManager.mount_modal(_day_end_confirmation, _day_end_input)
	_day_end_confirmation.present(SceneRouter.current_world == SceneRouter.World.INNER,
		"休息到明天？", "今天的主线已完成。还想做选做任务的话，可以留在今天。", "休息到明天", "继续今天")


func _close_day_end() -> void:
	UIManager.unmount_modal(_day_end_confirmation)
	_day_end_confirmation.queue_free()
	_day_end_confirmation = null
	_restore_focus(_day_end_focus)
	_day_end_focus = null


func _confirm_day_end() -> void:
	_close_day_end()
	GameSession.rest()


func _day_end_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_cancel"):
		_close_day_end()
		return true
	return event.is_action(&"shift_world")


func show_day_titles(titles: Array[String]) -> void:
	GameAudio.play(&"confirm")
	_day_title = (load(DAY_TITLE_PATH) as PackedScene).instantiate() as Control
	UIManager.mount_modal(_day_title, func(_event: InputEvent) -> bool: return true)
	await _day_title.call(&"play", titles, SceneRouter.current_world == SceneRouter.World.INNER)
	UIManager.unmount_modal(_day_title)
	_day_title.queue_free()
	_day_title = null


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel") or event.is_echo():
		return

	if _returning_home or SceneRouter.is_changing_scene() or _day_title != null:
		get_viewport().set_input_as_handled()
	elif _settings_menu != null:
		get_viewport().set_input_as_handled()
		if not _settings_menu.close_open_list():
			_close_settings()
	elif _pause_menu != null:
		var confirm_home: ConfirmationPanel = _pause_menu.get_node("%ConfirmHome")
		if confirm_home.visible:
			get_viewport().set_input_as_handled()
			_close_home_confirmation()
			return
		get_viewport().set_input_as_handled()
		_resume_game()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo() and not UIManager.has_modal() and not get_tree().paused and SceneRouter.is_in_game():
		get_viewport().set_input_as_handled()
		open_pause()


func _open_pause_menu() -> void:
	_focus_before_pause = get_viewport().gui_get_focus_owner()
	get_tree().paused = true
	_pause_menu = (load(PAUSE_MENU_PATH) as PackedScene).instantiate() as Control
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_skin_pause_menu()
	var resume_button: Button = _pause_menu.get_node("%ResumeGame")
	var settings_button: Button = _pause_menu.get_node("%Settings")
	var home_button: Button = _pause_menu.get_node("%ReturnHome")
	var save_button: Button = _pause_menu.get_node("%SaveButton")
	var load_button: Button = _pause_menu.get_node("%LoadButton")
	var can_access_save: bool = SceneRouter.is_on_map() and not UIManager.has_modal()
	save_button.disabled = not can_access_save
	load_button.disabled = not can_access_save
	if not can_access_save:
		save_button.focus_mode = Control.FOCUS_NONE
		load_button.focus_mode = Control.FOCUS_NONE
		_show_save_status("返回主地图后可保存或读取进度。")
	resume_button.pressed.connect(_resume_game)
	settings_button.pressed.connect(open_settings.bind(_pause_menu))
	save_button.pressed.connect(_save_game)
	load_button.pressed.connect(_load_game)
	var confirm_home: ConfirmationPanel = _pause_menu.get_node("%ConfirmHome")
	home_button.pressed.connect(_request_return_home)
	confirm_home.cancelled.connect(_close_home_confirmation)
	confirm_home.confirmed.connect(_return_to_home)
	UIManager.mount_modal(_pause_menu, Callable())
	resume_button.grab_focus()


func _skin_pause_menu() -> void:
	var inner := SceneRouter.current_world == SceneRouter.World.INNER
	var folder := "pause/" + Art.world_folder(inner) + "/"
	var panel: PanelContainer = _pause_menu.get_node("Center/Panel")
	Art.panel(panel, folder + "pause_panel", 0, Vector4.ZERO)
	_pause_menu.get_node("Center/Panel/Contents/Rule").color = Color("#736689") if inner else Color("#9b724e")
	var title: Label = _pause_menu.get_node("Center/Panel/Contents/Title")
	title.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Art.TEXT_LIGHT)
	var save_status: Label = _pause_menu.get_node("%SaveStatus")
	save_status.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Art.TEXT_LIGHT)
	_pause_menu.get_node("Center/Panel/Contents/TitleArtwork").texture = Art.texture(folder + "pause_title")
	for entry in PAUSE_BUTTON_ART:
		var button: Button = _pause_menu.get_node(entry[0])
		Art.button_family(button, folder + "button_" + entry[1] + "_", 0, Vector4.ZERO)
		Art.button_text(button, Art.INNER_LIGHT if inner else Art.TEXT_LIGHT)
		Art.caption(button, folder + "label_" + entry[2], entry[3])
	_refresh_pause_language()


func _refresh_pause_language() -> void:
	var english := TranslationServer.get_locale().begins_with("en")
	_pause_menu.get_node("Center/Panel/Contents/Title").visible = english
	_pause_menu.get_node("Center/Panel/Contents/TitleArtwork").visible = not english
	for entry in PAUSE_BUTTON_ART:
		var button: Button = _pause_menu.get_node(entry[0])
		var caption: TextureRect = button.get_node("ArtworkCaption")
		caption.visible = not english
		button.text = entry[4] if english else ""
		button.tooltip_text = entry[4]
		button.accessibility_name = tr(entry[4])


func _save_game() -> void:
	var result: Error = GameSession.save_game(_pause_menu)
	_show_save_status("已保存进度" if result == OK else "当前无法保存进度")


func _load_game() -> void:
	var result: Dictionary = GameSession.load_game(_pause_menu)
	if result["ok"]:
		_close_pause_menu()
		_focus_before_pause = null
		return

	match result["reason"]:
		&"missing_save":
			_show_save_status("还没有存档")
		&"invalid_save":
			_show_save_status("存档损坏或版本不兼容")
		_:
			_show_save_status("当前无法读取进度")


func _show_save_status(message: String) -> void:
	var status: Label = _pause_menu.get_node("%SaveStatus")
	status.text = message
	status.show()


func _resume_game() -> void:
	if not _returning_home:
		_close_pause_menu()
		_restore_focus(_focus_before_pause)
		_focus_before_pause = null


func _close_pause_menu() -> void:
	UIManager.unmount_modal(_pause_menu)
	_pause_menu.queue_free()
	_pause_menu = null
	get_tree().paused = false


func _request_return_home() -> void:
	if _returning_home:
		return
	if GameSession.is_current_progress_saved():
		_return_to_home()
	else:
		var confirm_home: ConfirmationPanel = _pause_menu.get_node("%ConfirmHome")
		_set_pause_focus_enabled(false)
		confirm_home.present(SceneRouter.current_world == SceneRouter.World.INNER, "返回首页",
			"未保存的进度将丢失。可在聚落地图的暂停菜单保存。", "返回首页", "继续游戏")


func _close_home_confirmation() -> void:
	_pause_menu.get_node("%ConfirmHome").hide()
	_set_pause_focus_enabled(true)
	_pause_menu.get_node("%ReturnHome").grab_focus()


func _set_pause_focus_enabled(enabled: bool) -> void:
	for entry in PAUSE_BUTTON_ART:
		var button: Button = _pause_menu.get_node(entry[0])
		button.focus_mode = Control.FOCUS_ALL if enabled and not button.disabled else Control.FOCUS_NONE


func _return_to_home() -> void:
	if _returning_home:
		return

	_returning_home = true
	_pause_menu.get_node("%ConfirmHome").hide()
	if await SceneRouter.open_home():
		DialogueSystem.close()
		_close_pause_menu()
		_focus_before_pause = null
	else:
		_set_pause_focus_enabled(true)
		_pause_menu.get_node("%ReturnHome").grab_focus()
		_pause_menu.get_node("%ReturnError").show()
	_returning_home = false


func _close_settings() -> void:
	_settings.save()
	UIManager.unmount_modal(_settings_menu)
	_settings_menu.queue_free()
	_settings_menu = null
	if is_instance_valid(_menu_before_settings):
		_menu_before_settings.show()
	_menu_before_settings = null
	_restore_focus(_focus_before_settings)
	_focus_before_settings = null


func _restore_focus(control: Variant) -> void:
	if is_instance_valid(control) and control.is_visible_in_tree():
		control.grab_focus()
