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
@onready var _display_hint: Label = %DisplayHint
@onready var _back: Button = %Back


func setup(settings: GameSettings, inner := false) -> void:
	_settings = settings
	_art_folder = "settings/" + Art.world_folder(inner) + "/"
	_skin_settings(inner)
	_volume.set_value_no_signal(_settings.master_volume)
	_update_volume_label(_settings.master_volume)
	_fullscreen.disabled = not _settings.can_change_display()
	_display_hint.visible = Engine.is_embedded_in_editor()
	_refresh_display()
	_volume.value_changed.connect(_apply_volume)
	_fullscreen.toggled.connect(_apply_fullscreen)
	_resolution.item_selected.connect(_apply_resolution)
	get_window().size_changed.connect(_refresh_display)
	_back.pressed.connect(closed.emit)
	Motion.reveal($Center/Panel)
	_volume.grab_focus()


func _skin_settings(inner: bool) -> void:
	var contents := $Center/Panel/Contents
	var text_colour := Art.INNER_LIGHT if inner else Art.INK
	$Background.color = Color(0.073, 0.056, 0.14, 0.87) if inner else Color(0.112, 0.084, 0.071, 0.84)
	Art.panel($Center/Panel, _art_folder + "settings_panel", 0, Vector4.ZERO)
	var title_image: TextureRect = contents.get_node("Title")
	var volume_image: TextureRect = contents.get_node("VolumeLabel")
	title_image.texture = Art.texture(_art_folder + "label_settings")
	volume_image.texture = Art.texture(_art_folder + "label_volume")
	contents.get_node("Rule").color = Color("#5c506c") if inner else Color("#a57d52")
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
	Art.button_family(_resolution, "info/" + Art.world_folder(inner) + "/button_")
	Art.button_text(_resolution, text_colour)
	Art.button_family(_back, _art_folder + "return_")
	Art.caption(_back, _art_folder + "label_return", Vector2(32, 15))
	Art.button(_fullscreen, [_art_folder + "fullscreen_row"], 0, Vector4(17, 3, 15, 3))
	for control: Button in [_resolution, _back, _fullscreen]:
		Art.button_focus(control, inner)
	var caption := TextureRect.new()
	caption.texture = Art.texture(_art_folder + "label_fullscreen")
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fullscreen.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	caption.offset_left = 17
	caption.offset_right = 80
	caption.offset_top = -7
	caption.offset_bottom = 8
	caption.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fullscreen.tooltip_text = "全屏显示"
	_fullscreen.text = ""
	_fullscreen.mouse_entered.connect(_refresh_toggle_art.bind("hover"))
	_fullscreen.mouse_exited.connect(_refresh_toggle_art.bind("normal"))
	_fullscreen.button_down.connect(_refresh_toggle_art.bind("pressed"))
	_fullscreen.button_up.connect(_refresh_toggle_art.bind("hover"))


func _refresh_toggle_art(state := "normal") -> void:
	if _fullscreen.disabled:
		state = "disabled"
	for slot in [&"checked", &"unchecked", &"checked_disabled", &"unchecked_disabled"]:
		var state_key := "on" if String(slot).begins_with("checked") else "off"
		_fullscreen.add_theme_icon_override(slot, Art.texture(_art_folder + "toggle_" + state_key + "_" + state))


func close_resolution_list() -> bool:
	var popup := _resolution.get_popup()
	if not popup.visible:
		return false
	popup.hide()
	_resolution.grab_focus()
	return true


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
	_resolution.tooltip_text = "窗口分辨率（当前 %d × %d）" % [pixels.x, pixels.y]


func _add_resolution(size: Vector2i) -> void:
	_resolution.add_item("%d × %d" % [size.x, size.y])
	_resolution.set_item_metadata(_resolution.item_count - 1, size)
