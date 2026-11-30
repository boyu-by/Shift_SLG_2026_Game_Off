extends PanelContainer

signal close_requested

const Art := preload("res://views/ui/ui_art.gd")
const ENTRY_SCENE := preload("res://views/hud/task_drawer_entry.tscn")
const VINE_ART := preload("res://assets/art/ui/new_hud/inner/task_vines.png")
const SLIDE_DISTANCE := 8.0

static var _saved_scroll := 0

var _motion: Tween
var _closing := false
var _rest_left: float
var _rest_right: float
var _entries: Array[Dictionary] = []
var _inner_art := false

@onready var _scroll: ScrollContainer = %TaskScroll
@onready var _list: VBoxContainer = %TaskList
@onready var _empty: Label = %EmptyTasks


func _ready() -> void:
	%CloseTasks.pressed.connect(close_requested.emit)
	draw.connect(_draw_vines)
	_rest_left = offset_left
	_rest_right = offset_right


func _draw_vines() -> void:
	if _inner_art:
		draw_texture_rect(VINE_ART, Rect2(Vector2.ZERO, size), false, Color.WHITE)


func set_inner_art(inner: bool) -> void:
	var switched := _inner_art != inner
	_inner_art = inner
	queue_redraw()
	var title: Label = $Contents/Header/Title
	var close_button: Button = %CloseTasks
	var text_colour := Art.INNER_LIGHT if inner else Color("#3a281b")
	title.add_theme_color_override(&"font_color", text_colour)
	_empty.add_theme_color_override(&"font_color", text_colour)
	var art := "new_hud/" + Art.world_folder(inner) + "/"
	Art.panel(self, art + "task_panel", 0, Vector4(13, 21, 14, 16))
	Art.badge(close_button, art + "close", inner)
	if switched:
		var entries := _entries
		_entries = []
		set_entries(entries)


func open_drawer() -> void:
	if is_open():
		return
	_stop_motion()
	if not visible:
		_rest_left = offset_left
		_rest_right = offset_right
		_set_slide(SLIDE_DISTANCE)
		modulate.a = 0.0
	_closing = false
	show()
	_motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_slide, offset_left - _rest_left, 0.0, 0.16)
	_motion.tween_property(self, "modulate:a", 1.0, 0.13)
	_restore_scroll.call_deferred(_saved_scroll)


func is_open() -> bool:
	return visible and not _closing


func close_drawer(animated := false) -> void:
	if not visible or (animated and _closing):
		return
	_saved_scroll = _scroll.scroll_vertical
	_stop_motion()
	if not animated:
		_hide_drawer()
		return
	_closing = true
	_motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_method(_set_slide, offset_left - _rest_left, SLIDE_DISTANCE, 0.13)
	_motion.tween_property(self, "modulate:a", 0.0, 0.12)
	_motion.finished.connect(_hide_drawer)


func _stop_motion() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null


func _hide_drawer() -> void:
	_closing = false
	_set_slide(0.0)
	hide()


func _set_slide(distance: float) -> void:
	offset_left = _rest_left + distance
	offset_right = _rest_right + distance


func reset_memory() -> void:
	close_drawer()
	_saved_scroll = 0
	var entries := _entries
	_entries = []
	set_entries(entries)


func set_entries(entries: Array[Dictionary]) -> void:
	if entries == _entries:
		return
	_entries = entries.duplicate(true)
	var position_before := _scroll.scroll_vertical
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_empty.visible = entries.is_empty()
	_scroll.visible = not entries.is_empty()
	var art := "new_hud/" + Art.world_folder(_inner_art) + "/"
	for entry in entries:
		var card: Control = ENTRY_SCENE.instantiate()
		_list.add_child(card)
		var title: Label = card.get_node("%EntryTitle")
		title.text = entry.get("title", "")
		title.add_theme_color_override(&"font_color", Color("#281f32") if _inner_art else Color("#3a281b"))
		Art.panel(card.get_node("Paper"), art + "task_card", 0, Vector4(35, 5, 9, 7))
	if visible:
		_restore_scroll.call_deferred(position_before)


func _restore_scroll(position_to_restore: int) -> void:
	if visible:
		_scroll.scroll_vertical = position_to_restore
