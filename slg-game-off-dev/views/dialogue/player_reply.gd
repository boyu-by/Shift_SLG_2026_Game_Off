extends Control

signal advance_requested

@onready var _face: TextureRect = $Face
@onready var _bubble: Panel = $Bubble
@onready var _scroll: ScrollContainer = $Bubble/Scroll
@onready var _text: Label = $Bubble/Scroll/Text
@onready var _face_home := _face.position
@onready var _bubble_home := _bubble.position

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


func present(line: String, can_advance: bool) -> void:
	_can_advance = can_advance
	if _text.text != line:
		GameAudio.play(&"reply")
		_text.text = line
		_scroll.scroll_vertical = 0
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
	_scroll.mouse_default_cursor_shape = cursor
	_highlight_bubble(_bubble.get_global_rect().has_point(get_global_mouse_position()))
	if visible:
		return

	_face.position = _face_home - Vector2(12, 0)
	_bubble.position = _bubble_home - Vector2(12, 0)
	modulate.a = 0.0
	show()
	_entrance = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_entrance.tween_property(_face, "position", _face_home, 0.16)
	_entrance.tween_property(_bubble, "position", _bubble_home, 0.16)
	_entrance.tween_property(self, "modulate:a", 1.0, 0.13)
	_entrance.finished.connect(func() -> void: _entrance = null)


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
