@tool
extends Control

signal back_requested
signal shift_requested

const Art := preload("res://views/ui/ui_art.gd")
const WorldFlipBadge := preload("res://views/ui/world_flip_badge.gd")
const TaskDrawer := preload("res://views/hud/task_drawer.gd")
const InteractionGuide := preload("res://views/facilities/interaction_guide.gd")
const FEEDBACK_SECONDS := 3.4
const TASK_NOTICE_SECONDS := 3.8
const TASK_NOTICE_BOTTOM := 68.0
const TASK_OBJECTIVE_BOTTOM := 56.0

static var _latest_feedback: Dictionary = {}
static var _feedback_expires_at := 0
static var _shown_notice_key := ""
static var _notice_expires_at := 0

var _show_weather := false
var _inner_art := false
var _dialogue_open := false
var _feedback_fade: Tween
var _notice_fade: Tween
var _notice: Dictionary = {}
var _objective: Dictionary = {}
var _objective_action := ""
var _place := ""
var _waiting_for_scene := true
var _task_drawer_opener: Button
var _restore_task_focus := false

@onready var _day_label: Label = %Day
@onready var _place_label: Label = %Place
@onready var _location: PanelContainer = $Location
@onready var _location_status: HBoxContainer = $Location/Lines/Status
@onready var _world_icon: TextureRect = %World
@onready var _weather_label: Label = %Weather
@onready var _shift_button: WorldFlipBadge = $ShiftButton
@onready var _quest_toggle: Button = %QuestToggle
@onready var _task_caption: ColorRect = $QuestToggle/EnglishCaption
@onready var _task_caption_label: Label = $QuestToggle/EnglishCaption/Label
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
	_shift_button.pressed.connect(_request_shift)
	$BackButton.pressed.connect(_request_back)
	$EndDay.pressed.connect(MenuSystem.open_day_end)
	_quest_toggle.pressed.connect(_toggle_tasks)
	_task_scrim.gui_input.connect(_dismiss_tasks_from_background)
	_task_notice.pressed.connect(_open_tasks.bind(_task_notice))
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
		_skin_world(_inner_art)
		_refresh_progress()
		_quest_drawer.refresh_language()
		_refresh_task_button()
		_display_feedback()


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and is_instance_valid(_quest_drawer):
		_quest_drawer.close_drawer()


func _process(_delta: float) -> void:
	if _waiting_for_scene and not SceneRouter.is_changing_scene():
		_waiting_for_scene = false
		_refresh_progress()
	if _notice.has("key") and Time.get_ticks_msec() >= _notice_expires_at:
		GameSession.expire_task_notice(_notice["key"])
	_update_navigation_card(_can_show_task_notice())
	_update_feedback_visibility()


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not _quest_drawer.visible or not _can_navigate():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_tasks()
	elif _quest_drawer.is_open() and UIManager.handle_focus_traversal(event, _quest_drawer):
		get_viewport().set_input_as_handled()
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
	_notice_expires_at = 0
	_notice.clear()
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


func _open_tasks(opener: Button = null) -> void:
	if _can_navigate():
		_task_drawer_opener = opener if opener != null else _quest_toggle
		_restore_task_focus = false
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
	_restore_task_focus = true
	_quest_drawer.close_drawer(true)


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
	_quest_toggle.accessibility_name = tr("任务簿")
	_quest_toggle.tooltip_text = tr("关闭任务簿") if open else tr("查看任务簿")
	if unread > 0:
		_quest_toggle.tooltip_text += tr("（%d 条更新）") % unread
	var folder := Art.world_folder(_inner_art)
	var badge := "new_hud/" + folder + "/" + ("task_open" if open else "task_closed")
	Art.button(_quest_toggle, [badge], 0, Vector4.ZERO)
	Art.apply_badge_feedback(_quest_toggle, badge, _inner_art)
	_task_caption.visible = TranslationServer.get_locale().begins_with("en")
	if _task_caption.visible:
		# Cover the baked caption using the badge's original paper color and bounds.
		var texture_width := Art.texture(badge).get_width()
		var caption_left := 22.0 if _inner_art else 20.0
		_task_caption.set_anchor(SIDE_LEFT, caption_left / texture_width, true)
		_task_caption.set_anchor(SIDE_RIGHT, (caption_left + 25.0) / texture_width, true)
		_task_caption.color = Color("#e5ddf3") if _inner_art else Color("#fffad5")
		_task_caption_label.add_theme_color_override(&"font_color", Color("#443d72") if _inner_art else Color("#594326"))
	if not open and _restore_task_focus:
		_restore_task_focus = false
		_update_navigation_card(_can_show_task_notice())
		var opener := _task_drawer_opener
		if is_instance_valid(opener) and opener.is_visible_in_tree():
			opener.grab_focus()
		elif _quest_toggle.is_visible_in_tree():
			_quest_toggle.grab_focus()
	_update_feedback_visibility()


func _refresh_task_notice() -> void:
	var next := GameSession.task_notice()
	if not next.has("key"):
		_shown_notice_key = ""
		_notice_expires_at = 0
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
			_notice_expires_at = Time.get_ticks_msec() + roundi(TASK_NOTICE_SECONDS * 1000.0)
			_finish_feedback()
	_refresh_task_button()
	_update_navigation_card(_can_show_task_notice())
	_update_feedback_visibility()


func _can_show_task_notice() -> bool:
	return _notice.has("key") and Time.get_ticks_msec() < _notice_expires_at and not _quest_drawer.visible and _can_navigate()


func _update_navigation_card(show_notice: bool) -> void:
	var show_objective := not _objective.is_empty() and _latest_feedback.is_empty() and not _quest_drawer.visible and _can_navigate()
	if show_notice:
		_set_navigation_copy(_notice["title"], _notice["message"], true)
	elif show_objective:
		_set_navigation_copy(_objective_action, _objective["summary"], false)
	_set_task_notice_visible(show_notice or show_objective)


func _set_navigation_copy(title: String, message: String, show_action: bool) -> void:
	title = tr(title)
	message = tr(message)
	var hint := tr("打开任务簿")
	if %TaskNoticeTitle.text == title and %TaskNoticeMessage.text == message \
			and _notice_action.visible == show_action and _task_notice.accessibility_description == message + " " + hint:
		return
	%TaskNoticeTitle.text = title
	%TaskNoticeMessage.text = message
	_notice_action.text = hint + " ›"
	_notice_action.visible = show_action
	_fit_notice_height()
	_task_notice.tooltip_text = "%s\n%s\n%s" % [title, message, hint]
	_task_notice.accessibility_name = title
	_task_notice.accessibility_description = message + " " + hint


func _fit_notice_height() -> void:
	var copy: VBoxContainer = $TaskNotice/Copy
	var heading: Label = %TaskNoticeTitle
	var message: Label = %TaskNoticeMessage
	var width := _task_notice.size.x - copy.offset_left + copy.offset_right
	heading.max_lines_visible = _wrapped_lines(heading.text, heading, width, heading.get_theme_font_size(&"font_size"))
	message.max_lines_visible = _wrapped_lines(message.text, message, width, message.get_theme_font_size(&"font_size"))
	var separation := copy.get_theme_constant(&"separation")
	var content := heading.max_lines_visible * heading.get_line_height() + message.max_lines_visible * message.get_line_height() + separation
	if _notice_action.visible:
		content += _notice_action.get_line_height() + separation
	var minimum_bottom := TASK_NOTICE_BOTTOM if _notice_action.visible else TASK_OBJECTIVE_BOTTOM
	_task_notice.offset_bottom = maxf(minimum_bottom, _task_notice.offset_top + content + copy.offset_top - copy.offset_bottom)


func _layout_notices() -> void:
	var left := _location.get_rect().end.x + 11.0
	var right := minf(size.x - 116.0, _quest_toggle.get_rect().position.x - 13.0)
	for card: Button in [_task_notice, _feedback]:
		card.offset_left = left
		card.offset_right = right - size.x
	_fit_notice_height()
	if not _latest_feedback.is_empty():
		_fit_feedback_height()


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
	_shift_button.skin(inner)
	_skin_localized_badge($EndDay, art + "end_day", info, "结束当天")
	Art.button_family($BackButton, info + "button_")
	Art.button_text($BackButton, Art.INNER_LIGHT if inner else Color("#302219"))
	Art.button_focus($BackButton, inner)
	_quest_drawer.set_inner_art(inner)
	_skin_task_notice(info, inner)
	_refresh_task_button()
	if not _latest_feedback.is_empty():
		_skin_feedback(_latest_feedback)


func _skin_localized_badge(button: Button, art: String, info: String, label: String) -> void:
	button.accessibility_name = tr(label)
	if TranslationServer.get_locale().begins_with("en"):
		button.text = label
		Art.button_family(button, info + "button_", 4, Vector4(5, 1, 5, 1))
		Art.button_text(button, Art.INNER_LIGHT if _inner_art else Art.INK)
		Art.button_focus(button, _inner_art)
	else:
		button.text = ""
		Art.badge(button, art, _inner_art)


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
