extends Control

signal advance_requested

@onready var _frame: Panel = $PortraitFrame
@onready var _nameplate: Panel = $PortraitFrame/PlayerNameplate
@onready var _player_name: Label = %PlayerName
@onready var _bubble: Panel = $Bubble
@onready var _text: Label = $Bubble/TextArea/Text
@onready var _frame_home := _frame.position
@onready var _bubble_home := _bubble.position

var _entrance: Tween
var _text_motion: Tween
var _idle_frame: StyleBoxFlat
var _hover_frame: StyleBoxFlat
var _can_advance := false


func _ready() -> void:
	_bubble.gui_input.connect(_on_bubble_input)
	_bubble.mouse_entered.connect(_highlight_bubble.bind(true))
	_bubble.mouse_exited.connect(_highlight_bubble.bind(false))
	refresh_player_name()


func refresh_player_name() -> void:
	_player_name.text = display_player_name()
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
	_can_advance = can_advance
	if _text.text != line:
		GameAudio.play(&"reply")
		_text.text = line
		if _text_motion != null:
			_text_motion.kill()
		_text.modulate.a = 1.0
		if visible:
			_text.modulate.a = 0.45
			_text_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_text_motion.tween_property(_text, "modulate:a", 1.0, 0.12)
			_text_motion.finished.connect(func() -> void: _text_motion = null)
	var cursor := Control.CURSOR_POINTING_HAND if can_advance else Control.CURSOR_ARROW
	_bubble.mouse_default_cursor_shape = cursor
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


static func display_player_name() -> String:
	var player_name := GameSession.player_name()
	return String(TranslationServer.translate(player_name)) if player_name == GameSession.DEFAULT_PLAYER_NAME else player_name


func pages_for(line: String) -> PackedStringArray:
	return paginate(_text, line)


func continue_x() -> float:
	return _bubble_home.x + _bubble.size.x + 7.0


static func paginate(label: Label, text: String) -> PackedStringArray:
	# A wrapped Label may grow to fit the previous page. Measure against its fixed text area.
	var area := label.get_parent_area_size()
	var paragraph := wrap_text(
		text, label.get_theme_font(&"font"), label.get_theme_font_size(&"font_size"), area.x
	)
	var pages := PackedStringArray()
	var page_start := 0
	var page_end := 0
	var page_height := 0.0
	var spacing := label.get_theme_constant(&"line_spacing")
	for row in paragraph.get_line_count():
		var row_range := paragraph.get_line_range(row)
		var row_height := maxf(paragraph.get_line_size(row).y, float(label.get_line_height()))
		if page_height > 0.0 and page_height + spacing + row_height > area.y:
			pages.append(text.substr(page_start, page_end - page_start).strip_edges())
			page_start = row_range.x
			page_height = 0.0
		if page_height > 0.0:
			page_height += spacing
		page_height += row_height
		page_end = row_range.y
	pages.append(text.substr(page_start, page_end - page_start).strip_edges())
	return pages


static func wrap_text(text: String, font: Font, font_size: int, width: float) -> TextParagraph:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.width = width
	paragraph.add_string(text, font, font_size)
	return paragraph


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
