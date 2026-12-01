@tool
extends Control

signal back_requested
signal shift_requested

const Art := preload("res://views/ui/ui_art.gd")
const TaskDrawer := preload("res://views/hud/task_drawer.gd")
const FEEDBACK_SECONDS := 3.4

static var _feedback_queue: Array[Dictionary] = []

var _show_weather := false
var _inner_art := false
var _dialogue_open := false
var _back_visible_before_dialogue := false
var _feedback_fade: Tween

@onready var _day_label: Label = %Day
@onready var _place_label: Label = %Place
@onready var _world_icon: TextureRect = %World
@onready var _weather_label: Label = %Weather
@onready var _gold_label: Label = %Gold
@onready var _quest_toggle: Button = %QuestToggle
@onready var _quest_drawer: TaskDrawer = %QuestDrawer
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


func show_feedback(message: String, _opens_tasks := false, announcement := false) -> void:
	if message.strip_edges().is_empty():
		return
	_feedback_queue.append({"message": message, "announcement": announcement})
	if _feedback_timer.is_stopped():
		_display_first_feedback()


func reset_for_new_run() -> void:
	_feedback_queue.clear()
	_feedback_timer.stop()
	_update_feedback_visibility()
	set_process(false)
	_quest_drawer.reset_memory()


func _request_shift() -> void:
	if _can_navigate() and GameSession.is_shift_enabled():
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


func close_work_record() -> void:
	_quest_drawer.close_drawer()


func set_dialogue_open(open: bool) -> void:
	if _dialogue_open == open:
		return
	_dialogue_open = open
	if open:
		_back_visible_before_dialogue = $BackButton.visible
		$BackButton.hide()
	else:
		$BackButton.visible = _back_visible_before_dialogue
	_refresh_available_controls()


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


func _refresh_progress() -> void:
	_day_label.text = "第 %d 天" % GameSession.day_number()
	_gold_label.text = str(GameSession.gold_count())
	_refresh_available_controls()
	var entries := GameSession.task_entries().filter(
		func(entry: Dictionary) -> bool: return entry.get("group") == "settled"
	)
	_quest_drawer.set_entries(entries)
	_refresh_weather()


func _refresh_available_controls() -> void:
	$ShiftButton.visible = not _dialogue_open and GameSession.is_shift_enabled()
	$EndDay.visible = not _dialogue_open and GameSession.day_end_task() != &""


func _start_art_motion() -> void:
	var hand: TextureRect = $DayDial/DialHand
	var swing := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	swing.tween_property(hand, "rotation", -0.12, 1.2)
	swing.tween_property(hand, "rotation", 0.1, 2.4)
	swing.tween_property(hand, "rotation", 0.0, 1.2)


func _refresh_task_button() -> void:
	var open := _quest_drawer.visible
	var art := "new_hud/" + Art.world_folder(_inner_art) + "/"
	_quest_toggle.tooltip_text = "关闭工作记录" if open else "查看工作记录"
	var badge := art + ("task_open" if open else "task_closed")
	Art.button(_quest_toggle, [badge], 0, Vector4.ZERO)
	Art.apply_badge_feedback(_quest_toggle, badge, _inner_art)
	_update_feedback_visibility()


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
	clock.offset_left = 16.0 if inner else 30.0
	clock.offset_right = 107.0 if inner else 105.0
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
	Art.panel($Location, art + "location_panel", 0, Vector4(9, 7, 9, 7))
	Art.panel($GoldPlate, art + "gold", 0, Vector4(38, 15, 6, 3))
	for entry in [[$ShiftButton, "shift"], [$PauseButton, "settings"], [$EndDay, "end_day"]]:
		Art.badge(entry[0], art + entry[1], inner)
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
	_feedback.icon = Art.texture("new_hud/" + Art.world_folder(_inner_art) + "/notice")
	Art.button(_feedback, [info + name], 6, Vector4(10, 4, 11, 6))
	Art.button_text(_feedback, Art.INNER_LIGHT if _inner_art else Color("#21180e"))


func _refresh_weather() -> void:
	_weather_label.visible = _show_weather
	if _show_weather and not Engine.is_editor_hint():
		_weather_label.text = "晴朗" if GameSession.airport_weather() == "clear" else "强风"


func _display_first_feedback() -> void:
	set_process(not _feedback_queue.is_empty())
	if _feedback_queue.is_empty():
		_update_feedback_visibility()
		return
	var first: Dictionary = _feedback_queue[0]
	_skin_feedback(first)
	_feedback.text = first["message"]
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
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


func _finish_feedback() -> void:
	_feedback_timer.stop()
	if not _feedback_queue.is_empty():
		_feedback_queue.pop_front()
	_display_first_feedback()
