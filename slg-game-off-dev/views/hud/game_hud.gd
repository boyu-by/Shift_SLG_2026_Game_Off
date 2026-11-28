@tool
extends Control

signal back_requested
signal shift_requested

const Art := preload("res://views/ui/ui_art.gd")
const TaskDrawer := preload("res://views/hud/task_drawer.gd")
const FEEDBACK_SECONDS := 3.4

static var _pending_ids: Dictionary = {}
static var _feedback_queue: Array[Dictionary] = []

var _show_weather := false
var _inner_art := false
var _pending_entries: Array[Dictionary] = []
var _announcement_scheduled := false
var _feedback_fade: Tween
var _pending_pulse: Tween

@onready var _day_label: Label = %Day
@onready var _place_label: Label = %Place
@onready var _world_icon: TextureRect = %World
@onready var _weather_label: Label = %Weather
@onready var _gold_label: Label = %Gold
@onready var _quest_toggle: Button = %QuestToggle
@onready var _quest_drawer: TaskDrawer = %QuestDrawer
@onready var _pending_dot: Panel = %TaskDot
@onready var _feedback: Button = %Feedback
@onready var _feedback_timer: Timer = %FeedbackTimer


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		return

	add_to_group(&"game_hud")
	$PauseButton.pressed.connect(MenuSystem.open_pause)
	$ShiftButton.pressed.connect(_request_shift)
	$BackButton.pressed.connect(_request_back)
	$EndDay.pressed.connect(MenuSystem.open_day_end)
	_quest_toggle.pressed.connect(_toggle_tasks)
	_quest_drawer.visibility_changed.connect(_refresh_task_button)
	_quest_drawer.close_requested.connect(_close_tasks)
	_quest_drawer.task_selected.connect(_open_task)
	_feedback.pressed.connect(_open_tasks_from_feedback)
	_feedback_timer.timeout.connect(_finish_feedback)
	GameSession.state_changed.connect(_refresh_progress)
	SceneRouter.world_changed.connect(_on_world_changed)
	_skin_world(SceneRouter.current_world == SceneRouter.World.INNER)
	_refresh_progress()
	_display_first_feedback()
	_start_art_motion()


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and is_instance_valid(_quest_drawer):
		_quest_drawer.close_drawer()


func _process(_delta: float) -> void:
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
	if not Engine.is_editor_hint():
		_skin_world(inner)
	_show_weather = show_weather and not inner
	_refresh_weather()


func set_location_colors(title: Color, detail: Color) -> void:
	_place_label.add_theme_color_override(&"font_color", title)
	_weather_label.add_theme_color_override(&"font_color", detail)


func show_feedback(message: String, opens_tasks := false, announcement := false) -> void:
	if message.strip_edges().is_empty():
		return
	_feedback_queue.append({"message": message, "opens_tasks": opens_tasks, "announcement": announcement})
	if _feedback_timer.is_stopped():
		_display_first_feedback()


func reset_for_new_run() -> void:
	_pending_ids.clear()
	_feedback_queue.clear()
	_feedback_timer.stop()
	_update_feedback_visibility()
	set_process(false)
	_quest_drawer.reset_memory()


func _request_shift() -> void:
	if _can_navigate():
		_quest_drawer.close_drawer()
		shift_requested.emit()


func _request_back() -> void:
	if _can_navigate():
		back_requested.emit()


func _can_navigate() -> bool:
	return not UIManager.has_modal() and not SceneRouter.is_changing_scene()


func _open_tasks() -> void:
	if _can_navigate():
		_quest_drawer.open_drawer()


func _toggle_tasks() -> void:
	if not _can_navigate():
		return
	if _quest_drawer.visible:
		_close_tasks()
	else:
		_open_tasks()


func _close_tasks() -> void:
	_quest_drawer.close_drawer()
	_quest_toggle.grab_focus()


func _open_task(task_id: StringName) -> void:
	if not _can_navigate():
		return
	_quest_drawer.close_drawer()
	GameSession.open_task(task_id)


func _refresh_progress() -> void:
	_day_label.text = "第 %d 天" % GameSession.day_number()
	_gold_label.text = str(GameSession.gold_count())
	var entries: Array[Dictionary] = GameSession.task_entries()
	_quest_drawer.set_entries(entries)
	_pending_entries = entries.filter(
		func(entry: Dictionary) -> bool: return entry["group"] in ["offered", "event"]
	)
	_pending_dot.visible = not _pending_entries.is_empty()
	if not _announcement_scheduled:
		_announcement_scheduled = true
		_announce_new_work.call_deferred()
	_refresh_weather()


func _start_art_motion() -> void:
	var hand: TextureRect = $DayDial/DialHand
	var swing := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	swing.tween_property(hand, "rotation", -0.12, 1.2)
	swing.tween_property(hand, "rotation", 0.1, 2.4)
	swing.tween_property(hand, "rotation", 0.0, 1.2)


func _pulse_pending_badge() -> void:
	if _pending_pulse:
		_pending_pulse.kill()
	_pending_dot.modulate.a = 1.0
	_pending_pulse = create_tween().set_loops(2).set_trans(Tween.TRANS_SINE)
	_pending_pulse.tween_property(_pending_dot, "modulate:a", 0.60, 0.24)
	_pending_pulse.tween_property(_pending_dot, "modulate:a", 1.0, 0.30)


func _refresh_task_button() -> void:
	var open := _quest_drawer.visible
	_quest_toggle.theme_type_variation = &"TaskBadgeOpen" if open else &"TaskBadge"
	_quest_toggle.tooltip_text = "关闭任务班表" if open else "查看任务班表"
	for state in Art.STATES:
		_quest_toggle.remove_theme_stylebox_override(state)
	if _inner_art:
		var normal := "inner/tasks-open" if open else "inner/tasks-idle"
		Art.button(_quest_toggle, [normal, "inner/tasks-open"], 0, Vector4.ZERO)
	_update_feedback_visibility()


func _on_world_changed(world: int) -> void:
	_skin_world(world == SceneRouter.World.INNER)
	_refresh_progress()


func _skin_world(inner: bool) -> void:
	_inner_art = inner
	var info := "info/" + Art.world_folder(inner) + "/"
	_world_icon.texture = Art.texture(info + "info_status_marker")
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color("#c6d5ff") if inner else Color("#ffb94f")
	badge.set_corner_radius_all(3)
	_pending_dot.add_theme_stylebox_override(&"panel", badge)
	var prefix := "inner/" if inner else ""
	var clock: TextureRect = $DayDial
	var hand: TextureRect = $DayDial/DialHand
	var pin: TextureRect = $DayDial/DialPin
	clock.texture = Art.texture(prefix + "dial-face")
	hand.texture = Art.texture(prefix + "dial-hand")
	pin.texture = Art.texture(prefix + "dial-pin")
	for layer in [hand, pin]:
		layer.anchor_right = 0.0 if inner else 1.0
		layer.anchor_bottom = 0.0 if inner else 1.0
	hand.offset_left = 30.0 if inner else 0.0
	hand.offset_top = 24.0 if inner else 0.0
	hand.offset_right = 65.0 if inner else 0.0
	hand.offset_bottom = 47.0 if inner else 0.0
	hand.pivot_offset = Vector2(2, 7) if inner else Vector2(39, 29)
	pin.offset_left = 27.0 if inner else 0.0
	pin.offset_top = 25.0 if inner else 0.0
	pin.offset_right = 38.0 if inner else 0.0
	pin.offset_bottom = 37.0 if inner else 0.0
	_day_label.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Color("#332014"))
	Art.panel($Location, prefix + "location-plate", 0, Vector4(48, 9, 10, 8))
	Art.panel($GoldPlate, prefix + "gold-plate", 0, Vector4(39, 7, 6, 3))
	for entry in [
		[$ShiftButton, "shift-idle", "shift-hover"],
		[$PauseButton, "settings-idle", "settings-hover"],
		[$EndDay, "end-day-idle", "end-day-hover"],
	]:
		Art.button(entry[0], [prefix + entry[1], prefix + entry[2]], 0, Vector4.ZERO)
	Art.button_family($BackButton, info + "button_")
	Art.button_text($BackButton, Art.INNER_LIGHT if inner else Color("#302219"))
	_quest_drawer.set_inner_art(inner)
	_refresh_task_button()
	if not _feedback_queue.is_empty():
		_skin_feedback(_feedback_queue[0])


func _skin_feedback(entry: Dictionary) -> void:
	var info := "info/" + Art.world_folder(_inner_art) + "/"
	var name := "float_tooltip"
	var announcement: bool = entry.get("announcement", false)
	if announcement:
		name = "top_notice_tall" if "\n" in entry["message"] else "top_notice"
	var icon_name := "task-notification" if announcement else "notification"
	_feedback.icon = Art.texture(("inner/" if _inner_art else "") + icon_name)
	Art.button(_feedback, [info + name], 6, Vector4(10, 4, 11, 6))
	Art.button_text(_feedback, Art.INNER_LIGHT if _inner_art else Color("#21180e"))


func _refresh_weather() -> void:
	_weather_label.visible = _show_weather
	if _show_weather and not Engine.is_editor_hint():
		_weather_label.text = "晴朗" if GameSession.airport_weather() == "clear" else "强风"


func _announce_new_work() -> void:
	_announcement_scheduled = false
	var current_pending: Dictionary = {}
	var new_person := false
	var new_event := false
	for entry in _pending_entries:
		var key: StringName = StringName(entry["id"])
		current_pending[key] = true
		if _pending_ids.has(key):
			continue
		if entry["group"] == "event":
			new_event = true
		else:
			new_person = true
	_pending_ids = current_pending
	if new_person or new_event:
		_pulse_pending_badge()
	if new_person and new_event:
		show_feedback("有访客等候接待。\n也有新的事件可查看。", true, true)
	elif new_person:
		show_feedback("有访客等候接待，可查看任务班表。", true, true)
	elif new_event:
		show_feedback("有新的事件解锁了。", true, true)


func _display_first_feedback() -> void:
	set_process(not _feedback_queue.is_empty())
	if _feedback_queue.is_empty():
		_update_feedback_visibility()
		return
	var first: Dictionary = _feedback_queue[0]
	var opens_tasks: bool = first["opens_tasks"]
	_skin_feedback(first)
	_feedback.text = first["message"]
	_feedback.tooltip_text = "查看任务班表" if opens_tasks else ""
	_feedback.mouse_filter = Control.MOUSE_FILTER_STOP if opens_tasks else Control.MOUSE_FILTER_IGNORE
	_feedback.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if opens_tasks else Control.CURSOR_ARROW
	_feedback_timer.start(FEEDBACK_SECONDS)
	_update_feedback_visibility()


func _update_feedback_visibility() -> void:
	var reveal := not _feedback_queue.is_empty() and not _quest_drawer.visible and _can_navigate()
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


func _open_tasks_from_feedback() -> void:
	if _can_navigate():
		_open_tasks()
		_finish_feedback()


func _finish_feedback() -> void:
	_feedback_timer.stop()
	if not _feedback_queue.is_empty():
		_feedback_queue.pop_front()
	_display_first_feedback()
