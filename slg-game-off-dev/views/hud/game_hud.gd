@tool
extends Control

signal back_requested
signal shift_requested

const Art := preload("res://views/ui/ui_art.gd")
const TaskDrawer := preload("res://views/hud/task_drawer.gd")
const InteractionGuide := preload("res://views/facilities/interaction_guide.gd")
const FEEDBACK_SECONDS := 3.4
const TASK_NOTICE_SECONDS := 3.8

static var _feedback_queue: Array[Dictionary] = []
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
@onready var _notice_action: Label = %TaskNoticeAction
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
	GameSession.state_changed.connect(_refresh_progress)
	GameSession.task_notice_changed.connect(_refresh_task_notice)
	SceneRouter.world_changed.connect(_on_world_changed)
	_skin_world(SceneRouter.current_world == SceneRouter.World.INNER)
	_refresh_progress()
	_display_first_feedback()
	_start_art_motion()


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and is_instance_valid(_quest_drawer):
		_quest_drawer.close_drawer()


func _process(delta: float) -> void:
	if _waiting_for_scene and not SceneRouter.is_changing_scene():
		_waiting_for_scene = false
		_refresh_progress()
	var requested_hint: bool = not _feedback_queue.is_empty() and not _feedback_queue[0]["task_hint"].is_empty()
	var reveal := not requested_hint and not _notice.is_empty() and _notice_seconds_left > 0.0 and not _quest_drawer.visible and _can_navigate()
	if reveal:
		_notice_seconds_left = maxf(0.0, _notice_seconds_left - delta)
		if _notice_seconds_left == 0.0:
			GameSession.expire_task_completion(_notice["key"])
	_update_navigation_card(reveal and _notice_seconds_left > 0.0)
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
	_place_label.text = place
	_show_weather = show_weather and not inner
	if not Engine.is_editor_hint():
		_skin_world(inner)
	_refresh_weather()


func set_location_colors(title: Color, detail: Color) -> void:
	_place_label.add_theme_color_override(&"font_color", title)
	_weather_label.add_theme_color_override(&"font_color", detail)


func show_feedback(message: String, _opens_tasks := false, announcement := false, task_hint := {}) -> void:
	if message.strip_edges().is_empty():
		return
	var feedback := {"message": message, "announcement": announcement, "task_hint": task_hint}
	if feedback in _feedback_queue:
		return
	_feedback_queue.append(feedback)
	if _feedback_timer.is_stopped():
		_display_first_feedback()


func reset_for_new_run() -> void:
	InteractionGuide.reset_visits()
	_feedback_queue.clear()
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
		var has_unread := not _notice.is_empty()
		_quest_drawer.open_drawer(has_unread)
		if has_unread:
			GameSession.acknowledge_task_notice()


func close_work_record() -> void:
	_quest_drawer.close_drawer()


func is_task_drawer_open() -> bool:
	return _quest_drawer.visible


func set_dialogue_open(open: bool) -> void:
	if _dialogue_open == open:
		return
	_dialogue_open = open
	if open:
		_quest_drawer.close_drawer()
	_refresh_available_controls()
	_update_navigation_card(false)
	_update_feedback_visibility()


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
	_day_label.text = "第%d天" % GameSession.day_number()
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
	var show_shift := not _dialogue_open or DialogueSystem.is_open_id(&"v2_p_controls")
	$ShiftButton.visible = show_shift and GameSession.is_shift_enabled()
	$PauseButton.visible = not _dialogue_open
	$BackButton.visible = not _dialogue_open and _has_back_button()
	_quest_toggle.visible = not _dialogue_open
	$EndDay.visible = not _dialogue_open and not _quest_drawer.visible and GameSession.day_end_task() != &""


func _has_back_button() -> bool:
	return false


func _discard_stale_hints(entries: Array[Dictionary]) -> void:
	if _feedback_queue.is_empty():
		return
	var first := _feedback_queue[0]
	var keep: Array[Dictionary] = []
	for feedback in _feedback_queue:
		var hint: Dictionary = feedback.get("task_hint", {})
		if hint.is_empty() or entries.any(func(entry: Dictionary) -> bool: return entry == hint):
			keep.append(feedback)
	_feedback_queue.assign(keep)
	if _feedback_queue.is_empty() or _feedback_queue[0] != first:
		_feedback_timer.stop()
		_display_first_feedback()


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
	var art := "new_hud/" + Art.world_folder(_inner_art) + "/"
	var unread: int = _notice.get("count", 0)
	_quest_toggle.tooltip_text = "关闭任务簿" if open else "查看任务簿"
	if unread > 0:
		_quest_toggle.tooltip_text += "（%d 条更新）" % unread
	var badge := art + ("task_open" if open else "task_closed")
	Art.button(_quest_toggle, [badge], 0, Vector4.ZERO)
	Art.apply_badge_feedback(_quest_toggle, badge, _inner_art)
	_update_feedback_visibility()


func _refresh_task_notice() -> void:
	var next := GameSession.task_notice()
	if next.is_empty() and (not _notice.is_empty() or not _waiting_for_scene):
		_shown_notice_key = ""
		_notice_seconds_left = 0.0
	if _notice == next:
		return
	_notice = next.duplicate()
	var count: int = _notice.get("count", 0)
	_task_unread.visible = count > 0
	_task_unread_count.text = str(count) if count < 100 else "99+"
	if not _notice.is_empty():
		var key: String = _notice["key"]
		if _shown_notice_key != key:
			_shown_notice_key = key
			_notice_seconds_left = TASK_NOTICE_SECONDS
			_set_task_notice_visible(false)
	_refresh_task_button()


func _update_navigation_card(show_notice: bool) -> void:
	_showing_notice = show_notice
	_notice_action.visible = show_notice
	var show_objective := not _objective.is_empty() and _feedback_queue.is_empty() and not _quest_drawer.visible and _can_navigate()
	if show_notice:
		_set_navigation_copy(_notice["title"], _notice["message"], "打开任务簿", 68.0)
	elif show_objective:
		_set_navigation_copy(_objective_action, _objective["summary"], "点击此卡片", 56.0)
	_set_task_notice_visible(show_notice or show_objective)


func _set_navigation_copy(title: String, message: String, hint: String, bottom: float) -> void:
	if %TaskNoticeTitle.text == title and %TaskNoticeMessage.text == message and _task_notice.accessibility_description == message + " " + hint:
		return
	%TaskNoticeTitle.text = title
	%TaskNoticeMessage.text = message
	_fit_notice_height(bottom)
	_task_notice.tooltip_text = "%s\n%s\n%s" % [title, message, hint]
	_task_notice.accessibility_name = title
	_task_notice.accessibility_description = message + " " + hint


func _fit_notice_height(minimum_bottom: float) -> void:
	var copy: VBoxContainer = $TaskNotice/Copy
	var heading: Label = %TaskNoticeTitle
	var message: Label = %TaskNoticeMessage
	var width := _task_notice.size.x - copy.offset_left + copy.offset_right
	heading.max_lines_visible = _wrapped_lines(heading.text, heading, width)
	message.max_lines_visible = _wrapped_lines(message.text, message, width)
	var content := heading.max_lines_visible * heading.get_line_height() + message.max_lines_visible * message.get_line_height() + 1
	if _notice_action.visible:
		content += _notice_action.get_line_height() + 1
	_task_notice.offset_bottom = maxf(minimum_bottom, _task_notice.offset_top + content + copy.offset_top - copy.offset_bottom)


func _wrapped_lines(copy: String, control: Control, width: float) -> int:
	var paragraph := TextParagraph.new()
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | TextServer.BREAK_MANDATORY
	paragraph.add_string(copy, control.get_theme_font(&"font"), control.get_theme_font_size(&"font_size"))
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
	for entry in [[$ShiftButton, "shift"], [$PauseButton, "settings"], [$EndDay, "end_day"]]:
		Art.badge(entry[0], art + entry[1], inner)
	Art.button_family($BackButton, info + "button_")
	Art.button_text($BackButton, Art.INNER_LIGHT if inner else Color("#302219"))
	_quest_drawer.set_inner_art(inner)
	_skin_task_notice(info, inner)
	_refresh_task_button()
	if not _feedback_queue.is_empty():
		_skin_feedback(_feedback_queue[0])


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
	_notice_action.add_theme_color_override(&"font_color", Color("#ebd4ff") if inner else Color("#382414"))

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
	_location.size = Vector2(90, 48 if _show_weather else 30)
	_task_notice.offset_left = _location.get_rect().end.x + 11.0
	_feedback.offset_left = _task_notice.offset_left
	if _show_weather and not Engine.is_editor_hint():
		_weather_label.text = "晴朗" if GameSession.airport_weather() == "clear" else "强风"


func _display_first_feedback() -> void:
	if _feedback_queue.is_empty():
		_update_feedback_visibility()
		return
	var first: Dictionary = _feedback_queue[0]
	_skin_feedback(first)
	_feedback.text = first["message"]
	_feedback.tooltip_text = first["message"]
	var style := _feedback.get_theme_stylebox(&"normal")
	var width := _feedback.size.x - style.get_minimum_size().x - 8.0 - _feedback.get_theme_constant(&"h_separation")
	var text_height := _feedback.get_theme_font(&"font").get_height(_feedback.get_theme_font_size(&"font_size"))
	var height := text_height * _wrapped_lines(_feedback.text, _feedback, width) + style.get_minimum_size().y + 6.0
	_feedback.offset_bottom = _feedback.offset_top + maxf(48.0, height)
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_timer.start(FEEDBACK_SECONDS)
	_update_feedback_visibility()


func _update_feedback_visibility() -> void:
	var reveal := not _feedback_queue.is_empty() and not _task_notice.visible and not _quest_drawer.visible and _can_navigate()
	_feedback_timer.paused = not reveal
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
	if not _feedback_queue.is_empty():
		_feedback_queue.pop_front()
	_display_first_feedback()
