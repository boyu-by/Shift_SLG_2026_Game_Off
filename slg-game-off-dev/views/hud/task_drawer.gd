extends PanelContainer

signal task_selected(task_id: StringName)
signal close_requested

const Art := preload("res://views/ui/ui_art.gd")
const ENTRY_SCENE := preload("res://views/hud/task_drawer_entry.tscn")
const GROUPS := [
	{ "id": "offered", "title": "待处理" },
	{ "id": "active", "title": "进行中" },
	{ "id": "settled", "title": "已结算" },
	{ "id": "event", "title": "独立事件" },
]
const DEFAULT_EXPANDED := {"offered": true, "active": true, "settled": false, "event": true}
const VINE_ART := preload("res://assets/art/ui/inner/task-paper-vine.png")
const SLIDE_DISTANCE := 8.0
const FOCUS_KEY := &"task_drawer_focus"

static var _expanded := DEFAULT_EXPANDED.duplicate()
static var _saved_scroll := 0

var _opening: Tween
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


func _draw_vines() -> void:
	if _inner_art:
		draw_texture_rect(VINE_ART, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.48))


func set_inner_art(inner: bool) -> void:
	var switched := _inner_art != inner
	_inner_art = inner
	queue_redraw()
	var title: Label = $Contents/Header/Title
	var close_button: Button = %CloseTasks
	var text_colour := Art.INNER_LIGHT if inner else Color("#3a281b")
	title.add_theme_color_override(&"font_color", text_colour)
	_empty.add_theme_color_override(&"font_color", text_colour)
	if inner:
		Art.panel(self, "inner/task-paper", 29, Vector4(15, 16, 17, 20))
		Art.button(close_button, ["inner/close-idle", "inner/close-hover"], 0, Vector4.ZERO)
	else:
		remove_theme_stylebox_override(&"panel")
		for state in Art.STATES:
			close_button.remove_theme_stylebox_override(state)
	if switched:
		var entries := _entries
		_entries = []
		set_entries(entries)


func open_drawer() -> void:
	if visible:
		return
	_rest_left = offset_left
	_rest_right = offset_right
	_set_slide(SLIDE_DISTANCE)
	modulate.a = 0.0
	show()
	_opening = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_opening.tween_method(_set_slide, SLIDE_DISTANCE, 0.0, 0.16)
	_opening.tween_property(self, "modulate:a", 1.0, 0.13)
	_restore_scroll.call_deferred(_saved_scroll)


func close_drawer() -> void:
	if visible:
		_saved_scroll = _scroll.scroll_vertical
	if _opening != null:
		_opening.kill()
		_opening = null
		_set_slide(0.0)
	hide()


func _set_slide(distance: float) -> void:
	offset_left = _rest_left + distance
	offset_right = _rest_right + distance


func reset_memory() -> void:
	close_drawer()
	_expanded.assign(DEFAULT_EXPANDED)
	_saved_scroll = 0
	var entries := _entries
	_entries = []
	set_entries(entries)


func set_entries(entries: Array[Dictionary]) -> void:
	if entries == _entries:
		return
	_entries = entries.duplicate(true)
	var position_before := _scroll.scroll_vertical
	var focused := get_viewport().gui_get_focus_owner()
	var focus_key := &""
	if focused != null and _list.is_ancestor_of(focused):
		focus_key = focused.get_meta(FOCUS_KEY, &"")
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	_empty.visible = entries.is_empty()
	_scroll.visible = not entries.is_empty()
	for group: Dictionary in GROUPS:
		var key: String = group["id"]
		var items := entries.filter(func(entry: Dictionary) -> bool: return entry.get("group") == key)
		if items.is_empty():
			continue
		if key == "offered":
			items = (
				items.filter(func(entry: Dictionary) -> bool: return entry.get("required", false))
				+ items.filter(func(entry: Dictionary) -> bool: return not entry.get("required", false))
			)
		elif key == "event":
			items.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
				return left.get("deadline_days", 0) < right.get("deadline_days", 0)
			)
		_add_group(key, group["title"], items)

	if visible:
		_restore_scroll.call_deferred(position_before)
		if focus_key != &"":
			_restore_focus.call_deferred(focus_key)


func _restore_scroll(position_to_restore: int) -> void:
	if visible:
		_scroll.scroll_vertical = position_to_restore


func _restore_focus(focus_key: StringName) -> void:
	if not visible or get_viewport().gui_get_focus_owner() != null:
		return
	for candidate: Control in _list.find_children("*", "Button", true, false):
		if candidate.is_visible_in_tree() and candidate.get_meta(FOCUS_KEY, &"") == focus_key:
			candidate.grab_focus()
			return
	%CloseTasks.grab_focus()


func _add_group(key: String, caption: String, entries: Array[Dictionary]) -> void:
	var heading := Button.new()
	heading.custom_minimum_size.y = 25.0
	heading.theme_type_variation = &"TaskGroup"
	heading.alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.toggle_mode = true
	heading.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	heading.set_meta(FOCUS_KEY, StringName("group/" + key))
	var art := "info/" + Art.world_folder(_inner_art) + "/"
	Art.button_family(heading, art + "button_")
	Art.button_text(heading, Art.INNER_LIGHT if _inner_art else Color("#24190f"))
	_list.add_child(heading)

	var items := VBoxContainer.new()
	items.add_theme_constant_override(&"separation", 4)
	_list.add_child(items)
	for entry in entries:
		var card: Control = ENTRY_SCENE.instantiate()
		items.add_child(card)
		_populate_card(card, entry, key)

	var is_expanded: bool = _expanded[key]
	var section_title := caption
	heading.set_pressed_no_signal(is_expanded)
	_set_group_open(key, section_title, heading, items, is_expanded)
	heading.toggled.connect(func(open: bool) -> void:
		_set_group_open(key, section_title, heading, items, open)
	)


func _set_group_open(key: String, caption: String, heading: Button, items: Control, open: bool) -> void:
	_expanded[key] = open
	items.visible = open
	heading.text = ("▾  " if open else "▸  ") + caption


func _populate_card(card: Control, entry: Dictionary, group: String) -> void:
	var title: Label = card.get_node("%EntryTitle")
	var note: Label = card.get_node("%EntryNote")
	var summary: Label = card.get_node("%EntrySummary")
	var hit: Button = card.get_node("%EntryHit")
	title.text = entry.get("title", "")
	summary.text = entry.get("summary", "")
	summary.visible = not summary.text.is_empty()

	var metadata := PackedStringArray()
	if group == "event" and entry.has("deadline_days"):
		var days: int = entry["deadline_days"]
		metadata.append("今日截止" if days <= 0 else "剩余 %d 天" % days)
		if days <= 0:
			note.add_theme_color_override(&"font_color", Color("#9e382b"))
	else:
		metadata.append("必做" if entry.get("required", false) else "可选")
		var issuer: String = entry.get("issuer", "")
		if not issuer.is_empty():
			metadata.append(issuer)
	note.text = " · ".join(metadata)

	var task_id := StringName(entry["id"])
	var available: bool = group != "settled" and entry.get("available", true)
	if _inner_art:
		var key := "inner/task-entry" if available or group == "settled" else "inner/task-entry-disabled"
		var paper: PanelContainer = card.get_node("Paper")
		var style := Art.frame(key, 7, Vector4(33, 5, 9, 7)).duplicate() as StyleBoxTexture
		style.texture_margin_left = 29
		paper.add_theme_stylebox_override(&"panel", style)
		for label in [title, note, summary, card.get_node("%EntryAction")]:
			label.add_theme_color_override(&"font_color", Color("#41374c") if label == note else Color("#281f32"))
	hit.visible = available
	card.get_node("%EntryAction").visible = available
	hit.tooltip_text = "打开任务「%s」" % title.text
	hit.set_meta(FOCUS_KEY, StringName("task/" + String(task_id)))
	hit.pressed.connect(task_selected.emit.bind(task_id))
