@tool
extends Control

signal back_requested
signal shift_requested

const Art := preload("res://views/ui/ui_art.gd")
const TaskDrawer := preload("res://views/hud/task_drawer.gd")
const InteractionGuide := preload("res://views/facilities/interaction_guide.gd")
const FEEDBACK_SECONDS := 3.4
const TASK_NOTICE_SECONDS := 3.8
const HEADER_GAP := 13.0

static var _latest_feedback: Dictionary = {}
static var _feedback_expires_at := 0
static var _shown_notice_key := ""
static var _notice_seconds_left := 0.0

var _show_weather := false
var _inner_art := false
var _dialogue_open := false
var _feedback_fade: Tween
var _notice_fade: Tween
var _notice: Dictionary = {}
var _objective: Dictionary = {}
var _objective_action := ""
var _place := ""
var _showing_notice := false
var _waiting_for_scene := true

@onready var _day_label: Label = %Day
@onready var _place_label: Label = %Place
@onready var _location: PanelContainer = $Location
@onready var _location_status: HBoxContainer = $Location/Lines/Status
@onready var _world_icon: TextureRect = %World
@onready var _weather_label: Label = %Weather
@onready var _quest_toggle: Button = %QuestToggle
@onready var _quest_drawer: TaskDrawer = %QuestDrawer
@onready var _task_scrim: ColorRect = $TaskScrim
@onready var _task_unread: PanelContainer = %TaskUnread
@onready var _task_unread_count: Label = %TaskUnreadCount
@onready var _task_notice: Button = %TaskNotice
@onready var _task_ornaments: Array[TextureRect] = [$TaskNotice/LeftOrnament, $TaskNotice/RightOrnament]
@onready var _feedback: Button = %Feedback
@onready var _feedback_timer: Timer = %FeedbackTimer


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		return

	add_to_group(&"game_hud")
	_dialogue_open = DialogueSystem.is_open()
	$PauseButton.pressed.connect(MenuSystem.open_pause)
	$ShiftButton.pressed.connect(_request_shift)
	$BackButton.pressed.connect(_request_back)
	$EndDay.pressed.connect(MenuSystem.open_day_end)
	_quest_toggle.pressed.connect(_toggle_tasks)
	_task_scrim.gui_input.connect(_dismiss_tasks_from_background)
	_task_notice.pressed.connect(_use_notice)
	_quest_drawer.visibility_changed.connect(_refresh_task_button)
	_quest_drawer.close_requested.connect(_close_tasks)
	_quest_drawer.task_requested.connect(_request_task)
	_feedback_timer.timeout.connect(_finish_feedback)
	resized.connect(_layout_notices)
	_location.resized.connect(_layout_notices)
	GameSession.state_changed.connect(_refresh_progress)
	GameSession.task_notice_changed.connect(_refresh_task_notice)
	SceneRouter.world_changed.connect(_on_world_changed)
	UIManager.modal_stack_changed.connect(_sync_modal_visibility)
	_sync_modal_visibility()
	_skin_world(SceneRouter.current_world == SceneRouter.World.INNER)
	_refresh_progress()
	_display_feedback()
	_start_art_motion()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not Engine.is_editor_hint():
		_place_label.text = _place
		_refresh_progress()
		_quest_drawer.refresh_language()
		_refresh_task_button()
		_display_feedback()


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and is_instance_valid(_quest_drawer):
		_quest_drawer.close_drawer()


func _process(delta: float) -> void:
	if _waiting_for_scene and not SceneRouter.is_changing_scene():
		_waiting_for_scene = false
		_refresh_progress()
	if _notice.has("key") and _notice_seconds_left > 0.0:
		_notice_seconds_left = maxf(0.0, _notice_seconds_left - delta)
		if _notice_seconds_left == 0.0:
			GameSession.expire_task_notice(_notice["key"])
	var show_notice := _notice.has("key") and _notice_seconds_left > 0.0 and not _quest_drawer.visible and _can_navigate()
	_update_navigation_card(show_notice)
	_update_feedback_visibility()


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not _quest_drawer.visible or not _can_navigate():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_tasks()
	elif event.is_action_pressed(&"shift_world"):
		get_viewport().set_input_as_handled()
		_request_shift()


func set_location(place: String, inner: bool, show_weather := false) -> void:
	_place = place
	_place_label.text = place
	_show_weather = show_weather
	if not Engine.is_editor_hint():
		_skin_world(inner)
	_refresh_weather()


func set_location_colors(title: Color, detail: Color) -> void:
	_place_label.add_theme_color_override(&"font_color", title)
	_weather_label.add_theme_color_override(&"font_color", detail)


func show_feedback(message: String, _opens_tasks := false, announcement := false, task_hint := {}) -> void:
	if message.strip_edges().is_empty():
		return
	_latest_feedback = {"message": message, "announcement": announcement, "task_hint": task_hint}
	_feedback_expires_at = Time.get_ticks_msec() + roundi(FEEDBACK_SECONDS * 1000.0)
	GameSession.dismiss_task_popup()
	_display_feedback()


func reset_for_new_run() -> void:
	InteractionGuide.reset_visits()
	_latest_feedback.clear()
	_feedback_timer.stop()
	_shown_notice_key = ""
	_notice_seconds_left = 0.0
	_notice.clear()
	_showing_notice = false
	_task_unread.hide()
	_set_task_notice_visible(false)
	_quest_drawer.reset_memory()
	_refresh_task_notice()
	_update_feedback_visibility()


func _request_shift() -> void:
	if _can_navigate() and GameSession.is_shift_enabled():
		_quest_drawer.close_drawer()
		shift_requested.emit()


func _request_back() -> void:
	if _can_navigate():
		back_requested.emit()


func _can_navigate() -> bool:
	return not _dialogue_open and not get_tree().paused and not UIManager.has_modal() and not SceneRouter.is_changing_scene()


func _open_tasks() -> void:
	if _can_navigate():
		var has_unread: bool = _notice.get("count", 0) > 0 or _notice.has("key")
		_quest_drawer.open_drawer(has_unread)
		if has_unread:
			GameSession.acknowledge_task_notice()


func close_work_record() -> void:
	_quest_drawer.close_drawer()


func is_task_drawer_open() -> bool:
	return _quest_drawer.visible


func map_overlay_exclusions() -> Array[Rect2]:
	var excluded: Array[Rect2] = []
	for piece: Control in [$DayDial, _location, $ShiftButton, $PauseButton, $BackButton, $EndDay, _quest_toggle, _task_notice, _feedback]:
		if piece.visible:
			excluded.append(piece.get_global_rect().grow(4.0))
	return excluded


func set_dialogue_open(open: bool) -> void:
	if _dialogue_open == open:
		return
	_dialogue_open = open
	_sync_modal_visibility()
	if open:
		_quest_drawer.close_drawer()
	_refresh_available_controls()
	_update_navigation_card(false)
	_update_feedback_visibility()


func _sync_modal_visibility() -> void:
	visible = _dialogue_open or not UIManager.has_modal()


func _toggle_tasks() -> void:
	if not _can_navigate():
		return
	GameAudio.play(&"page")
	if _quest_drawer.is_open():
		_close_tasks()
	else:
		_open_tasks()


func _close_tasks() -> void:
	_quest_drawer.close_drawer(true)
	_quest_toggle.grab_focus()


func _dismiss_tasks_from_background(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _can_navigate():
		_task_scrim.accept_event()
		_close_tasks()


func _request_task(task_id: StringName) -> void:
	if not _can_navigate():
		return
	_quest_drawer.close_drawer()
	_quest_toggle.grab_focus()
	GameSession.open_task(task_id)


func _use_notice() -> void:
	if _showing_notice or _objective.is_empty():
		_open_tasks()
	else:
		_request_task(_objective["id"])


func _refresh_progress() -> void:
	_day_label.text = tr("第%d天") % GameSession.day_number()
	_refresh_available_controls()
	var entries := GameSession.task_entries()
	_objective = GameSession.main_objective()
	_objective_action = GameSession.task_action_label(_objective) if not _objective.is_empty() else ""
	_discard_stale_hints(entries)
	_quest_drawer.set_entries(entries)
	var rest_locked := GameSession.chapter_number() in [1, 2, 3] and GameSession.day_end_task() == &""
	_quest_drawer.set_rest_locked(rest_locked, GameSession.day_end_task() != &"")
	_refresh_task_notice()
	_refresh_weather()


func _refresh_available_controls() -> void:
	$ShiftButton.visible = not _dialogue_open and GameSession.is_shift_enabled()
	$PauseButton.visible = not _dialogue_open
	$BackButton.visible = not _dialogue_open and _has_back_button()
	_quest_toggle.visible = not _dialogue_open
	$EndDay.visible = not _dialogue_open and not _quest_drawer.visible and GameSession.day_end_task() != &""


func _has_back_button() -> bool:
	return false


func _discard_stale_hints(entries: Array[Dictionary]) -> void:
	var hint: Dictionary = _latest_feedback.get("task_hint", {})
	if not hint.is_empty() and not entries.any(func(entry: Dictionary) -> bool: return entry == hint):
		_finish_feedback()


func _start_art_motion() -> void:
	var hand: TextureRect = $DayDial/DialHand
	var swing := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	swing.tween_property(hand, "rotation", -0.12, 1.2)
	swing.tween_property(hand, "rotation", 0.1, 2.4)
	swing.tween_property(hand, "rotation", 0.0, 1.2)


func _refresh_task_button() -> void:
	var open := _quest_drawer.visible
	_task_scrim.visible = open
	_refresh_available_controls()
	var unread: int = _notice.get("count", 0)
	_quest_toggle.toggle_mode = true
	_quest_toggle.set_pressed_no_signal(open)
	_quest_toggle.tooltip_text = tr("关闭任务簿") if open else tr("查看任务簿")
	if unread > 0:
		_quest_toggle.tooltip_text += tr("（%d 条更新）") % unread
	_update_feedback_visibility()


func _refresh_task_notice() -> void:
	var next := GameSession.task_notice()
	if not next.has("key"):
		_shown_notice_key = ""
		_notice_seconds_left = 0.0
	if _notice == next:
		return
	_notice = next.duplicate()
	var count: int = _notice.get("count", 0)
	_task_unread.visible = count > 0
	_task_unread_count.text = str(count) if count < 100 else "99+"
	if _notice.has("key"):
		var key: String = _notice["key"]
		if _shown_notice_key != key:
			_shown_notice_key = key
			_notice_seconds_left = TASK_NOTICE_SECONDS
			_finish_feedback()
	_refresh_task_button()


func _update_navigation_card(show_notice: bool) -> void:
	_showing_notice = show_notice
	var show_objective := not _objective.is_empty() and _latest_feedback.is_empty() and not _quest_drawer.visible and _can_navigate()
	if show_notice:
		_set_navigation_copy(_notice["title"], _notice["message"], tr("打开任务簿"))
	elif show_objective:
		_set_navigation_copy(_objective_action, _objective["summary"], tr("点击此卡片"))
	_set_task_notice_visible(show_notice or show_objective)


func _set_navigation_copy(title: String, message: String, hint: String) -> void:
	title = tr(title)
	message = tr(message)
	if %TaskNoticeTitle.text == title and %TaskNoticeMessage.text == message and _task_notice.accessibility_description == message + " " + hint:
		return
	%TaskNoticeTitle.text = title
	%TaskNoticeMessage.text = message
	_fit_notice_height()
	_task_notice.tooltip_text = "%s\n%s\n%s" % [title, message, hint]
	_task_notice.accessibility_name = title
	_task_notice.accessibility_description = message + " " + hint


func _fit_notice_height() -> void:
	var copy: VBoxContainer = $TaskNotice/Copy
	var heading: Label = %TaskNoticeTitle
	var message: Label = %TaskNoticeMessage
	var width := _task_notice.size.x - copy.offset_left + copy.offset_right
	var heading_lines := _fit_label(heading, width, 11, 1, 2)
	var body_lines := _fit_label(message, width, 10, 2, 3)
	# Label needs the height of the final line before applying negative line spacing.
	heading.custom_minimum_size.y = heading_lines * heading.get_line_height()
	message.custom_minimum_size.y = body_lines * message.get_line_height() + (2.0 if body_lines > 1 else 0.0)
	var content := heading.custom_minimum_size.y + message.custom_minimum_size.y
	_task_notice.offset_bottom = _task_notice.offset_top + maxf(30.0, content + copy.offset_top - copy.offset_bottom)


func _layout_notices() -> void:
	var left := maxf(228.0, _location.get_rect().end.x + HEADER_GAP)
	var right := _quest_toggle.get_rect().position.x - HEADER_GAP
	for card: Button in [_task_notice, _feedback]:
		card.offset_left = left
		card.offset_right = right - size.x
	_fit_notice_height()
	if not _latest_feedback.is_empty():
		_fit_feedback_height()


func _fit_label(label: Label, width: float, nominal_size: int, preferred_lines: int, maximum_lines: int) -> int:
	var font_size := nominal_size
	var lines := _wrapped_lines(label.text, label, width, font_size) if not label.text.is_empty() else 0
	while lines > preferred_lines and font_size > 9:
		font_size -= 1
		lines = _wrapped_lines(label.text, label, width, font_size)
	lines = mini(lines, maximum_lines)
	label.visible = not label.text.is_empty()
	label.max_lines_visible = maxi(1, lines)
	label.add_theme_font_size_override(&"font_size", font_size)
	return lines


func _wrapped_lines(copy: String, control: Control, width: float, font_size: int) -> int:
	var paragraph := TextParagraph.new()
	paragraph.width = maxf(1.0, width)
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | TextServer.BREAK_MANDATORY
	paragraph.add_string(copy, control.get_theme_font(&"font"), font_size)
	return maxi(1, paragraph.get_line_count())


func _set_task_notice_visible(reveal: bool) -> void:
	if _task_notice.visible == reveal:
		return
	if _notice_fade:
		_notice_fade.kill()
	_task_notice.visible = reveal
	if reveal:
		_task_notice.modulate.a = 0.45
		_notice_fade = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_notice_fade.tween_property(_task_notice, "modulate:a", 1.0, 0.18)


func _on_world_changed(world: int) -> void:
	_skin_world(world == SceneRouter.World.INNER)
	_refresh_progress()


func _skin_world(inner: bool) -> void:
	_inner_art = inner
	var folder := Art.world_folder(inner)
	var art := "new_hud/" + folder + "/"
	var info := "info/" + folder + "/"
	_world_icon.texture = Art.texture(info + "info_status_marker")
	var clock: TextureRect = $DayDial
	var hand: TextureRect = $DayDial/DialHand
	var pin: TextureRect = $DayDial/DialPin
	clock.texture = Art.texture(art + "clock_face")
	clock.offset_left = 26.0 if inner else 30.0
	clock.offset_right = 117.0 if inner else 105.0
	_day_label.position = Vector2(46, 62)
	_day_label.size = Vector2(39, 16)
	hand.texture = Art.texture(art + "clock_hand")
	hand.anchor_right = 0.0
	hand.anchor_bottom = 0.0
	hand.position = Vector2(37, 29) if inner else Vector2(-13, 28)
	hand.size = Vector2(51, 32)
	hand.pivot_offset = Vector2(4, 9) if inner else Vector2(50, 10)
	pin.texture = Art.texture(art + "clock_pin")
	pin.anchor_right = 0.0
	pin.anchor_bottom = 0.0
	pin.position = Vector2(33, 31) if inner else Vector2(30, 30)
	pin.size = Vector2(15, 15)
	_day_label.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Color("#332014"))
	Art.panel(_location, art + "location_panel", 6, Vector4(9, 5, 9, 5))
	Art.badge($PauseButton, art + "settings", inner)
	for button: Button in [$ShiftButton, _quest_toggle, $EndDay, $BackButton]:
		Art.button_family(button, info + "button_", 4, Vector4(5, 1, 5, 1))
		Art.button_text(button, Art.INNER_LIGHT if inner else Color("#302219"))
		Art.button_focus(button, inner)
	_quest_drawer.set_inner_art(inner)
	_skin_task_notice(info, inner)
	_refresh_task_button()
	if not _latest_feedback.is_empty():
		_skin_feedback(_latest_feedback)


func _skin_task_notice(info: String, inner: bool) -> void:
	var paper := Art.frame(info + "top_notice_tall", 16, Vector4.ZERO)
	var hover := paper.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1.14, 1.13, 1.10)
	_task_notice.add_theme_stylebox_override(&"normal", paper)
	for slot in [&"hover", &"pressed", &"hover_pressed"]:
		_task_notice.add_theme_stylebox_override(slot, hover)
	Art.button_focus(_task_notice, inner)
	var ornaments := Art.texture(info + "top_notice_ornaments")
	var ornament_size := ornaments.get_size() * Vector2(0.5, 1.0)
	for index in _task_ornaments.size():
		var piece := AtlasTexture.new()
		piece.atlas = ornaments
		piece.region = Rect2(Vector2(ornament_size.x * index, 0), ornament_size)
		_task_ornaments[index].texture = piece
	%TaskNoticeTitle.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Color("#27150b"))
	%TaskNoticeMessage.add_theme_color_override(&"font_color", Color("#ecddff") if inner else Color("#2b1a10"))

	var marker := StyleBoxFlat.new()
	marker.bg_color = Color("#7654ae") if inner else Color("#a63a21")
	marker.border_color = Color("#f5ddff") if inner else Color("#fff0b0")
	marker.set_border_width_all(1)
	marker.set_corner_radius_all(3)
	marker.content_margin_left = 3
	marker.content_margin_right = 3
	marker.anti_aliasing = false
	_task_unread.add_theme_stylebox_override(&"panel", marker)
	_task_unread_count.add_theme_color_override(&"font_color", Color("#fff7e7"))


func _skin_feedback(entry: Dictionary) -> void:
	var info := "info/" + Art.world_folder(_inner_art) + "/"
	var name := "float_tooltip"
	var announcement: bool = entry.get("announcement", false)
	if announcement:
		name = "top_notice_tall" if "\n" in entry["message"] else "top_notice"
	_feedback.icon = Art.texture("new_hud/" + Art.world_folder(_inner_art) + "/notice")
	Art.button(_feedback, [info + name], 6, Vector4(10, 4, 11, 6))
	Art.button_text(_feedback, Art.INNER_LIGHT if _inner_art else Color("#21180e"))


func _refresh_weather() -> void:
	_location_status.visible = _show_weather
	_location.size = Vector2(90, 44 if _show_weather else 30)
	if _show_weather and not Engine.is_editor_hint():
		match GameSession.map_weather(SceneRouter.current_world):
			"windy":
				_weather_label.text = "强风"
			"mist":
				_weather_label.text = "夜雾"
			_:
				_weather_label.text = "星夜" if _inner_art else "晴朗"
	if not Engine.is_editor_hint():
		_layout_notices.call_deferred()


func _display_feedback() -> void:
	var remaining := _feedback_expires_at - Time.get_ticks_msec()
	if _latest_feedback.is_empty() or remaining <= 0:
		_finish_feedback()
		return
	_skin_feedback(_latest_feedback)
	_feedback.text = tr(_latest_feedback["message"])
	_feedback.tooltip_text = _feedback.text
	_fit_feedback_height()
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_timer.start(float(remaining) / 1000.0)
	_update_navigation_card(false)
	_update_feedback_visibility()


func _fit_feedback_height() -> void:
	var style := _feedback.get_theme_stylebox(&"normal")
	var width := _feedback.size.x - style.get_minimum_size().x - 8.0 - _feedback.get_theme_constant(&"h_separation")
	var font_size := 11
	var lines := _wrapped_lines(_feedback.text, _feedback, width, font_size)
	if lines > 3:
		font_size = 10
		lines = _wrapped_lines(_feedback.text, _feedback, width, font_size)
	_feedback.add_theme_font_size_override(&"font_size", font_size)
	var height := _feedback.get_theme_font(&"font").get_height(font_size) * mini(4, lines) + style.get_minimum_size().y + 4.0
	_feedback.offset_bottom = _feedback.offset_top + maxf(32.0, height)


func _update_feedback_visibility() -> void:
	var reveal := not _latest_feedback.is_empty() and not _task_notice.visible and not _quest_drawer.visible and _can_navigate()
	if _feedback.visible == reveal:
		return
	if _feedback_fade:
		_feedback_fade.kill()
	_feedback.visible = reveal
	if reveal:
		_feedback.modulate.a = 0.45
		_feedback_fade = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_feedback_fade.tween_property(_feedback, "modulate:a", 1.0, 0.14)


func _finish_feedback() -> void:
	_feedback_timer.stop()
	_latest_feedback.clear()
	_update_feedback_visibility()
