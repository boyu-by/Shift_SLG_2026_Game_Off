extends Control

signal closed

const Art := preload("res://views/ui/ui_art.gd")
const Motion := preload("res://views/ui/panel_motion.gd")
const GameSettings := preload("res://app/game_settings.gd")

var _settings: GameSettings
var _art_folder := ""

@onready var _volume: HSlider = %MasterVolume
@onready var _volume_value: Label = %VolumeValue
@onready var _fullscreen: CheckButton = %Fullscreen
@onready var _resolution: OptionButton = %WindowResolution
@onready var _language: OptionButton = %Language
@onready var _display_hint: Label = %DisplayHint
@onready var _back: Button = %Back
@onready var _contents: Control = $Center/Panel/Contents


func setup(settings: GameSettings, inner := false) -> void:
	_settings = settings
	_art_folder = "settings/" + Art.world_folder(inner) + "/"
	_skin_settings(inner)
	_volume.set_value_no_signal(_settings.master_volume)
	_update_volume_label(_settings.master_volume)
	_fullscreen.disabled = not _settings.can_change_display()
	_display_hint.visible = Engine.is_embedded_in_editor()
	_language.add_item("简体中文")
	_language.add_item("English")
	_language.select(GameSettings.LANGUAGES.find(_settings.language))
	_refresh_display()
	_volume.value_changed.connect(_apply_volume)
	_fullscreen.toggled.connect(_apply_fullscreen)
	_resolution.item_selected.connect(_apply_resolution)
	_language.item_selected.connect(_apply_language)
	get_window().size_changed.connect(_refresh_display)
	_back.pressed.connect(closed.emit)
	Motion.reveal($Center/Panel)
	_volume.grab_focus()


func _skin_settings(inner: bool) -> void:
	var text_colour := Art.INNER_LIGHT if inner else Art.INK
	$Background.color = Color(0.073, 0.056, 0.14, 0.87) if inner else Color(0.112, 0.084, 0.071, 0.84)
	Art.panel($Center/Panel, _art_folder + "settings_panel", 0, Vector4.ZERO)
	for label_name in ["Title", "VolumeLabel", "LanguageLabel", "ResolutionLabel"]:
		_contents.get_node(label_name).add_theme_color_override(&"font_color", text_colour)
	_contents.get_node("TitleArtwork").texture = Art.texture(_art_folder + "label_settings")
	_contents.get_node("VolumeArtwork").texture = Art.texture(_art_folder + "label_volume")
	_contents.get_node("Rule").color = Color("#5c506c") if inner else Color("#a57d52")
	_volume_value.add_theme_color_override(&"font_color", text_colour)
	var volume_pad := Vector4(0, 4, 0, 4)
	_volume.add_theme_stylebox_override(&"slider", Art.frame(_art_folder + "volume_track", 3, volume_pad))
	_volume.add_theme_stylebox_override(&"grabber_area", Art.frame(_art_folder + "volume_fill", 1, Vector4(0, 2, 0, 2)))
	_volume.add_theme_stylebox_override(&"grabber_area_highlight", Art.frame(_art_folder + "volume_fill", 1, Vector4(0, 2, 0, 2)))
	_volume.add_theme_icon_override(&"grabber", Art.texture(_art_folder + "volume_knob_normal"))
	_volume.add_theme_icon_override(&"grabber_highlight", Art.texture(_art_folder + "volume_knob_hover"))
	_volume.add_theme_icon_override(&"grabber_disabled", Art.texture(_art_folder + "volume_knob_disabled"))
	_volume.drag_started.connect(func() -> void:
		_volume.add_theme_icon_override(&"grabber_highlight", Art.texture(_art_folder + "volume_knob_pressed"))
	)
	_volume.drag_ended.connect(func(_changed: bool) -> void:
		_volume.add_theme_icon_override(&"grabber_highlight", Art.texture(_art_folder + "volume_knob_hover"))
	)
	for control: OptionButton in [_resolution, _language]:
		Art.button_family(control, "info/" + Art.world_folder(inner) + "/button_")
		Art.button_text(control, text_colour)
		_skin_option_popup(control.get_popup(), inner)
	Art.button_family(_back, _art_folder + "return_")
	Art.button_text(_back, text_colour)
	Art.caption(_back, _art_folder + "label_return", Vector2(32, 15))
	Art.button(_fullscreen, [_art_folder + "fullscreen_row"], 0, Vector4(17, 3, 15, 3))
	Art.button_text(_fullscreen, text_colour)
	_fullscreen.get_node("ArtworkCaption").texture = Art.texture(_art_folder + "label_fullscreen")
	for control: Button in [_resolution, _language, _back, _fullscreen]:
		Art.button_focus(control, inner)
	_fullscreen.tooltip_text = "全屏显示"
	_fullscreen.mouse_entered.connect(_refresh_toggle_art.bind("hover"))
	_fullscreen.mouse_exited.connect(_refresh_toggle_art.bind("normal"))
	_fullscreen.button_down.connect(_refresh_toggle_art.bind("pressed"))
	_fullscreen.button_up.connect(_refresh_toggle_art.bind("hover"))
	_refresh_localized_art()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_settings) and is_node_ready():
		_refresh_localized_art()


func _refresh_localized_art() -> void:
	var english := TranslationServer.get_locale().begins_with("en")
	for pair in [["Title", "TitleArtwork"], ["VolumeLabel", "VolumeArtwork"]]:
		_contents.get_node(pair[0]).visible = english
		_contents.get_node(pair[1]).visible = not english
	_fullscreen.get_node("ArtworkCaption").visible = not english
	_fullscreen.text = "全屏显示" if english else ""
	_fullscreen.accessibility_name = tr("全屏显示")
	_back.get_node("ArtworkCaption").visible = not english
	_back.text = "返回" if english else ""
	_back.accessibility_name = tr("返回")
	_volume.accessibility_name = tr("主音量")
	_language.accessibility_name = tr("语言")
	_resolution.accessibility_name = tr("窗口分辨率")


func _skin_option_popup(popup: PopupMenu, inner: bool) -> void:
	var backdrop := StyleBoxFlat.new()
	backdrop.bg_color = Color("#272139") if inner else Color("#382921")
	backdrop.border_color = Color("#b4a1e1") if inner else Color("#ca9d68")
	backdrop.set_border_width_all(1)
	backdrop.set_content_margin_all(5.0)
	backdrop.anti_aliasing = false
	var hovered := StyleBoxFlat.new()
	hovered.bg_color = Color("#5b4c78") if inner else Color("#725139")
	hovered.set_content_margin_all(4.0)
	hovered.anti_aliasing = false
	var popup_theme := Theme.new()
	popup_theme.default_font = _language.get_theme_default_font()
	popup_theme.default_font_size = 12
	popup_theme.set_stylebox(&"panel", &"PopupMenu", backdrop)
	popup_theme.set_stylebox(&"hover", &"PopupMenu", hovered)
	var text_colour := Art.INNER_LIGHT if inner else Art.TEXT_LIGHT
	popup_theme.set_color(&"font_color", &"PopupMenu", text_colour)
	popup_theme.set_color(&"font_hover_color", &"PopupMenu", text_colour)
	popup_theme.set_constant(&"v_separation", &"PopupMenu", 5)
	popup.theme = popup_theme


func _refresh_toggle_art(state := "normal") -> void:
	if _fullscreen.disabled:
		state = "disabled"
	for slot in [&"checked", &"unchecked", &"checked_disabled", &"unchecked_disabled"]:
		var state_key := "on" if String(slot).begins_with("checked") else "off"
		_fullscreen.add_theme_icon_override(slot, Art.texture(_art_folder + "toggle_" + state_key + "_" + state))


func close_open_list() -> bool:
	for control: OptionButton in [_language, _resolution]:
		var popup := control.get_popup()
		if popup.visible:
			popup.hide()
			control.grab_focus()
			return true
	return false


func _apply_language(index: int) -> void:
	_settings.set_language(GameSettings.LANGUAGES[index])
	_settings.save()
	_refresh_display()


func _apply_volume(value: float) -> void:
	_settings.master_volume = value
	_update_volume_label(value)


func _update_volume_label(value: float) -> void:
	_volume_value.text = "%d%%" % roundi(value)


func _apply_fullscreen(enabled: bool) -> void:
	_settings.set_fullscreen(enabled)
	_refresh_display()


func _apply_resolution(index: int) -> void:
	_settings.set_windowed_size(_resolution.get_item_metadata(index) as Vector2i)
	_refresh_display()


func _refresh_display() -> void:
	var fullscreen := _settings.is_fullscreen()
	var managed := _settings.can_change_display()
	_fullscreen.set_pressed_no_signal(fullscreen)
	_refresh_toggle_art()
	_resolution.disabled = not managed or fullscreen
	_refresh_focus_order()
	_resolution.clear()

	var current := _settings.windowed_size() if managed else get_window().size
	var sizes: Array[Vector2i] = [current]
	if managed:
		sizes = _settings.supported_window_sizes()
	var selected := sizes.find(current)
	for size: Vector2i in sizes:
		_add_resolution(size)
	if selected < 0:
		selected = _resolution.item_count
		_add_resolution(current)
	_resolution.select(selected)

	var pixels := get_window().size
	_resolution.tooltip_text = tr("窗口分辨率（当前 %d × %d）") % [pixels.x, pixels.y]


func _refresh_focus_order() -> void:
	_fullscreen.focus_mode = Control.FOCUS_NONE if _fullscreen.disabled else Control.FOCUS_ALL
	_resolution.focus_mode = Control.FOCUS_NONE if _resolution.disabled else Control.FOCUS_ALL
	var order: Array[Control] = [_volume]
	if not _fullscreen.disabled:
		order.append(_fullscreen)
	order.append(_language)
	if not _resolution.disabled:
		order.append(_resolution)
	order.append(_back)
	for index in order.size():
		var control := order[index]
		control.focus_next = control.get_path_to(order[(index + 1) % order.size()])
		control.focus_previous = control.get_path_to(order[posmod(index - 1, order.size())])
		control.focus_neighbor_bottom = control.focus_next
		control.focus_neighbor_top = control.focus_previous


func _add_resolution(size: Vector2i) -> void:
	_resolution.add_item("%d × %d" % [size.x, size.y])
	_resolution.set_item_metadata(_resolution.item_count - 1, size)
