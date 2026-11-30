extends Control

signal advance_requested

@onready var _face: TextureRect = $Face
@onready var _bubble: Panel = $Bubble
@onready var _scroll: ScrollContainer = $Bubble/Scroll
@onready var _text: Label = $Bubble/Scroll/Text
@onready var _face_home := _face.position
@onready var _bubble_home := _bubble.position

var _entrance: Tween


func _ready() -> void:
	_bubble.gui_input.connect(_on_bubble_input)
	_scroll.gui_input.connect(_on_bubble_input)


func present(line: String, can_advance: bool) -> void:
	if _text.text != line:
		_text.text = line
		_scroll.scroll_vertical = 0
	var cursor := Control.CURSOR_POINTING_HAND if can_advance else Control.CURSOR_ARROW
	_bubble.mouse_default_cursor_shape = cursor
	_scroll.mouse_default_cursor_shape = cursor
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


func dismiss() -> void:
	if _entrance != null:
		_entrance.kill()
		_entrance = null
	hide()


func set_suspended(suspended: bool) -> void:
	if _entrance != null and _entrance.is_valid():
		if suspended:
			_entrance.pause()
		else:
			_entrance.play()


func _on_bubble_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		advance_requested.emit()
