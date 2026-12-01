extends Control

signal advance_requested

@onready var _frame: Panel = $PortraitFrame
@onready var _nameplate: Panel = $PortraitFrame/PlayerNameplate
@onready var _player_name: Label = %PlayerName
@onready var _bubble: Panel = $Bubble
@onready var _scroll: ScrollContainer = $Bubble/Scroll
@onready var _text: Label = $Bubble/Scroll/Text
@onready var _frame_home := _frame.position
@onready var _bubble_home := _bubble.position
@onready var _bubble_height := _bubble.size.y
@onready var _bubble_width := _bubble.size.x

var _entrance: Tween
var _text_motion: Tween
var _idle_frame: StyleBoxFlat
var _hover_frame: StyleBoxFlat
var _can_advance := false


func _ready() -> void:
	_bubble.gui_input.connect(_on_bubble_input)
	_scroll.gui_input.connect(_on_bubble_input)
	_bubble.mouse_entered.connect(_highlight_bubble.bind(true))
	_bubble.mouse_exited.connect(_highlight_bubble.bind(false))
	_player_name.text = GameSession.player_name()
	_player_name.tooltip_text = _player_name.text
	var font := _player_name.get_theme_font(&"font")
	var name_width := ceilf(font.get_string_size(_player_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
	_nameplate.size.x = clampf(name_width + 12.0, 68.0, 174.0)
	_nameplate.position.x = maxf(-_frame_home.x + 4.0, floorf((_frame.size.x - _nameplate.size.x) * 0.5))


func skin_world(inner: bool) -> void:
	var frame := _bubble.get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	frame.bg_color = Color("#50485e") if inner else Color("#faf0d4")
	frame.border_color = Color("#a59bc4") if inner else Color("#9e7040")
	_idle_frame = frame
	_hover_frame = frame.duplicate() as StyleBoxFlat
	_hover_frame.bg_color = Color("#5d5370") if inner else Color("#fff5dd")
	_hover_frame.border_color = Color("#c9b8ec") if inner else Color("#b5824b")
	_highlight_bubble(false)
	_text.add_theme_color_override(&"font_color", Color("#f3eaff") if inner else Color("#2e2421"))
	var edge := Color("#b2a3e1") if inner else Color("#c99855")
	var dark := Color("#362a53") if inner else Color("#52301c")
	_frame.add_theme_stylebox_override(&"panel", _portrait_style(dark, edge, 2, 8))
	$PortraitFrame/Inset.add_theme_stylebox_override(&"panel", _portrait_style(
		Color("#716592") if inner else Color("#af8257"), Color("#8c7db9") if inner else Color("#855932"), 1, 5))
	_nameplate.add_theme_stylebox_override(&"panel", _portrait_style(dark, edge, 1, 4))
	_player_name.add_theme_color_override(&"font_color", Color("#f2eaff") if inner else Color("#fff0c6"))


func _portrait_style(fill: Color, edge: Color, border: int, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(corner)
	style.anti_aliasing = false
	return style


func present(line: String, can_advance: bool) -> void:
	var layout_changed := _can_advance != can_advance
	_can_advance = can_advance
	if _text.text != line:
		GameAudio.play(&"reply")
		_text.text = line
		_scroll.scroll_vertical = 0
		layout_changed = true
		if _text_motion != null:
			_text_motion.kill()
		_text.modulate.a = 1.0
		if visible:
			_text.modulate.a = 0.45
			_text_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_text_motion.tween_property(_text, "modulate:a", 1.0, 0.12)
			_text_motion.finished.connect(func() -> void: _text_motion = null)
	if layout_changed:
		_fit_bubble()
	var cursor := Control.CURSOR_POINTING_HAND if can_advance else Control.CURSOR_ARROW
	_bubble.mouse_default_cursor_shape = cursor
	_scroll.mouse_default_cursor_shape = cursor
	_highlight_bubble(_bubble.get_global_rect().has_point(get_global_mouse_position()))
	if visible:
		return

	_frame.position = _frame_home - Vector2(12, 0)
	_bubble.position = _bubble_home - Vector2(12, 0)
	modulate.a = 0.0
	show()
	_entrance = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_entrance.tween_property(_frame, "position", _frame_home, 0.16)
	_entrance.tween_property(_bubble, "position", _bubble_home, 0.16)
	_entrance.tween_property(self, "modulate:a", 1.0, 0.13)
	_entrance.finished.connect(func() -> void: _entrance = null)


func reveal_next_page() -> bool:
	var bar := _scroll.get_v_scroll_bar()
	var bottom := ceili(bar.max_value - bar.page)
	if not bar.visible or _scroll.scroll_vertical >= bottom:
		return false
	var page := maxi(1, floori(_scroll.size.y - _text.get_line_height()))
	_scroll.scroll_vertical = mini(bottom, _scroll.scroll_vertical + page)
	return true


func continue_x() -> float:
	return _bubble_home.x + _bubble.size.x + 7.0


func _fit_bubble() -> void:
	var width := _bubble_width
	var horizontal_padding := _scroll.offset_left - _scroll.offset_right + 10.0
	var vertical_padding := _scroll.offset_top - _scroll.offset_bottom
	var height := wrapped_height(_text, width - horizontal_padding) + vertical_padding
	if _can_advance and height > _bubble_height + 20.0:
		width += 48.0
		height = wrapped_height(_text, width - horizontal_padding) + vertical_padding
	var growth := clampf(ceilf(height - _bubble_height), 0.0, 28.0)
	if _entrance != null:
		_entrance.kill()
		_entrance = null
		_frame.position = _frame_home
		modulate.a = 1.0
	_bubble.size = Vector2(width, _bubble_height + growth)
	_bubble.position.y = _bubble_home.y - growth
	$Bubble/Tail.position.y = growth


static func wrapped_height(label: Label, width: float) -> float:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.width = width
	paragraph.add_string(label.text, label.get_theme_font(&"font"), label.get_theme_font_size(&"font_size"))
	return paragraph.get_size().y + maxi(0, paragraph.get_line_count() - 1) * label.get_theme_constant(&"line_spacing")


func dismiss() -> void:
	if _entrance != null:
		_entrance.kill()
		_entrance = null
	if _text_motion != null:
		_text_motion.kill()
		_text_motion = null
	_text.modulate.a = 1.0
	hide()


func set_suspended(suspended: bool) -> void:
	for tween: Tween in [_entrance, _text_motion]:
		if tween != null and tween.is_valid():
			if suspended:
				tween.pause()
			else:
				tween.play()


func _highlight_bubble(hovered: bool) -> void:
	var frame := _hover_frame if hovered and _can_advance else _idle_frame
	if frame != null:
		_bubble.add_theme_stylebox_override(&"panel", frame)
		$Bubble/Tail.color = frame.bg_color


func _on_bubble_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		if _can_advance:
			advance_requested.emit()
