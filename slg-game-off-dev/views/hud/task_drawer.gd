extends PanelContainer

signal close_requested
signal task_requested(task_id: StringName)

const Art := preload("res://views/ui/ui_art.gd")
const ENTRY_SCENE := preload("res://views/hud/task_drawer_entry.tscn")
const SLIDE_DISTANCE := 8.0
const INNER_SCROLL_COLORS := {
	&"scroll": Color("#c7ace444"), &"grabber": Color("#a28bcc"),
	&"grabber_highlight": Color("#d7c2f1"), &"grabber_pressed": Color("#d7c2f1"),
}

static var _saved_scroll := 0

var _motion: Tween
var _closing := false
var _rest_left: float
var _rest_right: float
var _entries: Array[Dictionary] = []
var _inner_art := false

@onready var _scroll: ScrollContainer = %TaskScroll
@onready var _required: VBoxContainer = %RequiredEntries
@onready var _optional: VBoxContainer = %OptionalEntries
@onready var _rest_hint: Label = %RestHint
@onready var _rest_action: Button = %RestAction


func _ready() -> void:
	%CloseTasks.pressed.connect(close_requested.emit)
	_rest_action.pressed.connect(task_requested.emit.bind(&"rest"))
	draw.connect(_draw_vines)
	_rest_left = offset_left
	_rest_right = offset_right


func _draw_vines() -> void:
	if _inner_art:
		var vines := Art.frame("new_hud/inner/task_vines", 44, Vector4.ZERO)
		vines.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))


func set_inner_art(inner: bool) -> void:
	var switched := _inner_art != inner
	_inner_art = inner
	queue_redraw()
	var title: Label = $Contents/Header/Title
	var close_button: Button = %CloseTasks
	var text_colour := Art.INNER_LIGHT if inner else Color("#3a281b")
	var muted_colour := Color("#ddcee9") if inner else Color("#685244")
	var priority_colour := Color("#ffedbf") if inner else Color("#803e27")
	title.add_theme_color_override(&"font_color", text_colour)
	%RequiredHeading.add_theme_color_override(&"font_color", priority_colour)
	%OptionalHeading.add_theme_color_override(&"font_color", text_colour)
	%RequiredEmpty.add_theme_color_override(&"font_color", muted_colour)
	%OptionalEmpty.add_theme_color_override(&"font_color", muted_colour)
	_rest_hint.add_theme_color_override(&"font_color", priority_colour)
	Art.button_family(_rest_action, "info/" + Art.world_folder(inner) + "/button_", 4, Vector4(6, 2, 6, 2))
	Art.button_text(_rest_action, text_colour)
	Art.button_focus(_rest_action, inner)
	var art := "new_hud/" + Art.world_folder(inner) + "/"
	Art.panel(self, art + "task_panel", 48, Vector4(16, 21, 16, 16))
	Art.badge(close_button, art + "close", inner)
	_skin_scrollbar(inner)
	if switched:
		_render_entries()


func _skin_scrollbar(inner: bool) -> void:
	var bar := _scroll.get_v_scroll_bar()
	for part: StringName in INNER_SCROLL_COLORS:
		bar.remove_theme_stylebox_override(part)
		if inner:
			var style := bar.get_theme_stylebox(part).duplicate() as StyleBoxFlat
			style.bg_color = INNER_SCROLL_COLORS[part]
			bar.add_theme_stylebox_override(part, style)


func open_drawer(reset_scroll := false) -> void:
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
	%CloseTasks.grab_focus()
	_restore_scroll.call_deferred(0 if reset_scroll else _saved_scroll)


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


func set_rest_locked(locked: bool, available: bool) -> void:
	_rest_hint.visible = locked
	_rest_action.visible = available
	%RequiredEmpty.text = "今日主线已完成。" if available else "暂无必做任务。"


func set_entries(entries: Array[Dictionary]) -> void:
	if entries == _entries:
		return
	_entries = entries.duplicate(true)
	_render_entries()


func refresh_language() -> void:
	_render_entries()


func _render_entries() -> void:
	var position_before := _scroll.scroll_vertical
	for section in [_required, _optional]:
		for child in section.get_children():
			section.remove_child(child)
			child.queue_free()

	var ink := Color("#28213a") if _inner_art else Color("#36251a")
	var detail := Color("#544567") if _inner_art else Color("#634c3a")
	var accent := Color("#7964ad") if _inner_art else Color("#b16b31")
	var divider := Color("#afa3bf") if _inner_art else Color("#c5ad90")
	var required_paper := Color("#f2ebff") if _inner_art else Color("#fff3d0")
	var optional_paper := Color("#e8e3ee") if _inner_art else Color("#f3ebd8")
	var required_card := _paper(required_paper, accent, Vector4(8, 6, 7, 6), 3)
	var optional_card := _paper(optional_paper, divider, Vector4(8, 6, 7, 6), 1)
	var active_tag := _paper(Color("#e0d1f8") if _inner_art else Color("#f5d99b"), accent, Vector4(4, 1, 4, 1), 1)
	var waiting_tag := _paper(optional_paper, divider, Vector4(4, 1, 4, 1), 1)
	var action_ink := Color("#554285") if _inner_art else Color("#864924")
	var action_outline := _paper(Color.TRANSPARENT, action_ink, Vector4.ZERO, 1)
	var clear_button := StyleBoxEmpty.new()

	for entry in _entries:
		var required: bool = entry.get("required", false)
		var section := _required if required else _optional
		var card := ENTRY_SCENE.instantiate() as PanelContainer
		section.add_child(card)
		var title: Label = card.get_node("%EntryTitle")
		var status: Label = card.get_node("%EntryStatus")
		var summary: Label = card.get_node("%EntrySummary")
		var action: Label = card.get_node("%EntryAction")
		var button: Button = card.get_node("%OpenTask")
		var tag: PanelContainer = card.get_node("%EntryTag")
		title.text = entry.get("title", "")
		status.text = entry.get("status", "")
		summary.text = entry.get("summary", "")
		summary.visible = not summary.text.is_empty()
		title.add_theme_color_override(&"font_color", ink)
		status.add_theme_color_override(&"font_color", ink)
		summary.add_theme_color_override(&"font_color", detail)
		card.add_theme_stylebox_override(&"panel", required_card if required else optional_card)
		tag.add_theme_stylebox_override(&"panel", active_tag if status.text == "进行中" else waiting_tag)
		var target: StringName = entry.get("destination", &"")
		button.visible = target != &""
		action.visible = button.visible
		if button.visible:
			action.text = GameSession.task_action_label(entry) + " ›"
			action.add_theme_color_override(&"font_color", action_ink)
			button.tooltip_text = summary.text
			button.accessibility_name = "%s · %s" % [title.text, action.text]
			button.accessibility_description = summary.text
			button.add_theme_stylebox_override(&"normal", clear_button)
			for state in [&"hover", &"pressed", &"hover_pressed", &"focus"]:
				button.add_theme_stylebox_override(state, action_outline)
			button.pressed.connect(task_requested.emit.bind(entry["id"]))
	%RequiredEmpty.visible = _required.get_child_count() == 0
	%OptionalEmpty.visible = _optional.get_child_count() == 0
	if visible:
		_restore_scroll.call_deferred(position_before)


func _paper(fill: Color, border: Color, margins: Vector4, accent_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_left = accent_width
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	style.anti_aliasing = false
	return style


func _restore_scroll(position_to_restore: int) -> void:
	if visible:
		_scroll.scroll_vertical = position_to_restore
