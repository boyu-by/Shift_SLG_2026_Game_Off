extends Control

signal advance_requested
signal skip_requested
signal choice_selected(index: int)
signal shift_confirmed
signal close_requested

const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const Art := preload("res://views/ui/ui_art.gd")
const Motion := preload("res://views/ui/panel_motion.gd")
const PlayerReply := preload("res://views/dialogue/player_reply.gd")
const CHARACTER_INTERVAL := 1.0 / 44.0
const PHRASE_BREAKS := "，、；：,;:"
const SENTENCE_BREAKS := "。！？…!?\n"
const MAX_NUMBERED_CHOICES := 9
const MAX_PANEL_GROWTH := 48.0

var _focus_before_overlay: Control
var _typing: Tween
var _portrait_motion: Tween
var _action_motion: Tween
var _portrait_ghost: TextureRect
var _portrait_lift := 0.0
var _mirror_counterpart: Texture2D
var _actions_revealed := false
var _reveal_times := PackedFloat32Array()
var _has_choices := false
var _has_next := false
var _is_narration := false
var _player_line := false
var _shift_available := true
var _inner_art := false
var _recorded_line_variants: Array[String] = []

@onready var _speaker: Label = %Speaker
@onready var _portrait_slot: Control = $PortraitClip
@onready var _portrait: TextureRect = %Portrait
@onready var _panel: Panel = $Panel
@onready var _speaker_plate: PanelContainer = $SpeakerPlate
@onready var _toolbar: HBoxContainer = $Toolbar
@onready var _line: Label = %Line
@onready var _line_scroll: ScrollContainer = %LineScroll
@onready var _player_reply: PlayerReply = $PlayerReply
@onready var _actions: GridContainer = %Actions
@onready var _continue_left := _actions.offset_left
@onready var _continue_right := _actions.offset_right
@onready var _continue_top := _actions.offset_top
@onready var _continue_bottom := _actions.offset_bottom
@onready var _panel_top := _panel.offset_top
@onready var _plate_top := _speaker_plate.offset_top
@onready var _plate_bottom := _speaker_plate.offset_bottom
@onready var _toolbar_top := _toolbar.offset_top
@onready var _toolbar_bottom := _toolbar.offset_bottom
@onready var _history_button: Button = %OpenHistory
@onready var _close_button: Button = %CloseDialogue
@onready var _skip_button: Button = %SkipDialogue
@onready var _history_panel: Control = %HistoryPanel
@onready var _history_log: RichTextLabel = %HistoryLog
@onready var _history_close: Button = %CloseHistory
@onready var _shift_button: Button = %ShiftDialogue
@onready var _shift_prompt: Control = %ShiftPrompt
@onready var _cancel_shift: Button = %CancelShift
@onready var _confirm_shift: Button = %ConfirmShift
@onready var _exit_prompt: ConfirmationPanel = %ExitPrompt


func _ready() -> void:
	get_tree().call_group(&"game_hud", &"close_work_record")
	get_tree().call_group(&"game_hud", &"set_dialogue_open", true)
	_portrait_ghost = _portrait.duplicate(0) as TextureRect
	_portrait_ghost.name = "PreviousPortrait"
	_portrait_ghost.modulate.a = 0.0
	_portrait_ghost.hide()
	_portrait_slot.add_child(_portrait_ghost)
	_portrait_slot.move_child(_portrait_ghost, 0)
	_player_reply.advance_requested.connect(request_advance)
	_portrait_slot.resized.connect(_fit_portrait)
	$SpeakerPlate.hide()
	_history_button.pressed.connect(_show_history)
	_history_close.pressed.connect(_hide_history)
	_close_button.pressed.connect(_show_exit_prompt)
	_skip_button.pressed.connect(skip_requested.emit)
	_shift_button.pressed.connect(show_shift_prompt)
	_cancel_shift.pressed.connect(dismiss_shift_prompt)
	_confirm_shift.pressed.connect(_confirm_world_shift)
	_exit_prompt.cancelled.connect(_hide_exit_prompt)
	_exit_prompt.confirmed.connect(close_requested.emit)
	$Panel.gui_input.connect(_on_text_input)
	_line_scroll.gui_input.connect(_on_text_input)
	SceneRouter.world_changed.connect(_skin_world)
	_skin_world(SceneRouter.current_world)
	_shift_button.visible = _shift_available


func _exit_tree() -> void:
	get_tree().call_group(&"game_hud", &"set_dialogue_open", false)


func set_speaker(display_name: String) -> void:
	_speaker.text = display_name
	_speaker.tooltip_text = display_name
	var plate := $SpeakerPlate as PanelContainer
	plate.visible = not display_name.is_empty()
	if not plate.visible:
		return
	var frame := plate.get_theme_stylebox(&"panel")
	var width := plate.size.x - frame.get_minimum_size().x
	var font := _speaker.get_theme_font(&"font")
	var scale := 12
	while scale > 9 and font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, scale).x > width:
		scale -= 1
	_speaker.add_theme_font_size_override(&"font_size", scale)


func restore_previous_line(display_name: String, portrait: Texture2D, text: String) -> void:
	set_speaker(display_name)
	set_portrait(portrait)
	_line.text = text
	_line.visible_characters = -1
	_fit_line_panel()


func set_portrait(portrait: Texture2D) -> void:
	if portrait != null and portrait == _mirror_counterpart:
		portrait = null
	if _portrait.texture == portrait:
		return
	if _portrait_motion != null:
		_portrait_motion.kill()
		_portrait_motion = null
	var previous := _portrait.texture
	if previous != null and (not _portrait_ghost.visible or _portrait.modulate.a >= _portrait_ghost.modulate.a):
		_portrait_ghost.texture = previous
		_portrait_ghost.texture_filter = _portrait.texture_filter
		_portrait_ghost.modulate.a = _portrait.modulate.a
		_portrait_ghost.show()
	var has_ghost := _portrait_ghost.visible
	_portrait.texture = portrait
	_portrait_lift = 0.0 if portrait == null or has_ghost else 8.0
	_fit_portrait()
	if portrait == null and not has_ghost:
		return
	_portrait_motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if portrait != null:
		var is_small_sprite := portrait.get_width() <= 64 and portrait.get_height() <= 64
		_portrait.texture_filter = Control.TEXTURE_FILTER_NEAREST if is_small_sprite else Control.TEXTURE_FILTER_LINEAR
		_portrait.modulate.a = 0.0
		_portrait_motion.tween_property(_portrait, "modulate:a", 1.0, 0.20)
		if not has_ghost:
			_portrait_motion.tween_method(_lift_portrait, 8.0, 0.0, 0.20)
	if has_ghost:
		_portrait_motion.tween_property(_portrait_ghost, "modulate:a", 0.0, 0.15)
	_portrait_motion.finished.connect(_settle_portrait)


func _settle_portrait() -> void:
	_portrait_motion = null
	_portrait.modulate.a = 1.0
	_portrait_ghost.modulate.a = 0.0
	_portrait_ghost.hide()
	_portrait_ghost.texture = null
	_lift_portrait(0.0)


func _fit_portrait() -> void:
	_fit_texture(_portrait, _portrait_lift)
	_fit_texture(_portrait_ghost, 0.0)


func _lift_portrait(amount: float) -> void:
	_portrait_lift = roundf(amount)
	_fit_texture(_portrait, _portrait_lift)


func _fit_texture(view: TextureRect, lift: float) -> void:
	if view.texture == null:
		return
	var source_size := view.texture.get_size()
	var slot_size := _portrait_slot.size
	var zoom := minf(slot_size.x / source_size.x, slot_size.y / source_size.y)
	var drawn_size := (source_size * zoom).round()
	view.offset_left = -floorf(drawn_size.x * 0.5)
	view.offset_right = ceilf(drawn_size.x * 0.5)
	view.offset_top = -drawn_size.y + lift
	view.offset_bottom = lift


func set_shift_available(available: bool) -> void:
	_shift_available = available
	if not is_node_ready():
		return
	_shift_button.visible = available
	if not available and _shift_prompt.visible:
		dismiss_shift_prompt()


func set_cancel_available(available: bool) -> void:
	_close_button.visible = available


func reserve_mirror_space(counterpart: Texture2D = null) -> void:
	_mirror_counterpart = counterpart
	_portrait_slot.anchor_left = 0.0
	_portrait_slot.anchor_right = 0.0
	_portrait_slot.offset_left = 2.0
	_portrait_slot.offset_right = 94.0
	_portrait_slot.offset_top = -144.0


func _skin_world(world: int) -> void:
	_inner_art = world == SceneRouter.World.INNER
	var folder := Art.world_folder(_inner_art)
	var info := "info/" + folder + "/"
	var history: PanelContainer = $HistoryPanel/HistoryBook
	var title: Label = $HistoryPanel/HistoryBook/Pages/Header/Title
	var text_colour := Art.INNER_LIGHT if _inner_art else Art.TEXT_LIGHT
	Art.panel(history, info + "info_board", 7, Vector4(16, 10, 16, 15))
	for label: Label in [title, %EmptyHistory]:
		label.add_theme_color_override(&"font_color", text_colour)
	_history_log.add_theme_color_override(&"default_color", text_colour)
	Art.button_family(_history_close, info + "button_")
	Art.button_text(_history_close, text_colour)
	Art.button_focus(_history_close, _inner_art)
	var shift_panel: PanelContainer = $ShiftPrompt/PromptPanel
	Art.panel(shift_panel, info + "float_confirm", 8, Vector4(16, 12, 16, 13))
	Art.button_family(_confirm_shift, info + "button_")
	Art.button_family(_cancel_shift, info + "button_")
	var shift_text := Art.INNER_LIGHT if _inner_art else Art.INK
	var target_world := SceneRouter.World.SURFACE if _inner_art else SceneRouter.World.INNER
	$ShiftPrompt/PromptPanel/Content/Title.text = "翻转到%s？" % SceneRouter.world_name(target_world)
	for button: Button in [_confirm_shift, _cancel_shift]:
		Art.button_text(button, shift_text)
		Art.button_focus(button, _inner_art)
	for label: Label in [$ShiftPrompt/PromptPanel/Content/Title, %ShiftMessage]:
		label.add_theme_color_override(&"font_color", shift_text)
	var art := "new_hud/" + folder + "/"
	Art.panel($Panel, art + "dialogue_panel", 0, Vector4.ZERO)
	Art.panel($SpeakerPlate, art + "dialogue_name", 0, Vector4(6, 8, 7, 3))
	Art.badge(_shift_button, art + "shift", _inner_art)
	Art.badge(_history_button, art + "dialogue_history", _inner_art)
	Art.badge(_close_button, art + "dialogue_close", _inner_art)
	Art.button_family(_skip_button, info + "button_", 4, Vector4(4, 1, 4, 1))
	Art.button_text(_skip_button, shift_text)
	Art.button_focus(_skip_button, _inner_art)
	$Shade.color = Color(0.09, 0.075, 0.16, 0.23) if _inner_art else Color(0.1, 0.066, 0.039, 0.19)
	_line.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art else Color("#20150f"))
	_speaker.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art else Color("#fff0cf"))
	_player_reply.skin_world(_inner_art)
	for action: Button in _actions.get_children():
		_skin_action(action, action.get_meta(&"refusal", false))

func set_shift_ends_dialogue(ends_dialogue: bool) -> void:
	if ends_dialogue:
		%ShiftMessage.text += "\n这段对话会中断，请翻转回原世界继续。"


func show_line(
	text: String,
	player_line: bool,
	choices: Array[String],
	has_next: bool,
	refusal_indices: Array[int] = [],
	refresh_current := false,
	narration := false,
) -> void:
	_is_narration = narration
	if _typing != null:
		_typing.kill()
		_typing = null
	if _action_motion != null:
		_action_motion.kill()
		_action_motion = null
	_actions_revealed = false
	_has_choices = not choices.is_empty()
	_player_line = player_line
	_actions.modulate = Color.WHITE if _has_choices else Color(1.0, 1.0, 1.0, 0.54)
	_has_next = has_next
	if not refresh_current:
		_recorded_line_variants.clear()

	for action in _actions.get_children():
		_actions.remove_child(action)
		action.queue_free()

	if not player_line:
		_line.text = text
		_line.visible_characters = 0
		_line_scroll.scroll_vertical = 0
		_fit_line_panel()
	else:
		_set_panel_growth(0.0)
		_player_reply.present(text, not _has_choices)
	var has_background := not _line.text.is_empty()
	_panel.visible = has_background
	_toolbar.offset_top = _panel.offset_top + _toolbar_top - _panel_top if has_background else -139.0
	_toolbar.offset_bottom = _toolbar.offset_top + _toolbar_bottom - _toolbar_top
	_layout_actions(choices.size(), has_background)
	if choices.is_empty():
		_add_action("显示全文", request_advance)
	else:
		for index in choices.size():
			var caption := choices[index]
			if index < MAX_NUMBERED_CHOICES:
				caption = "%d. %s" % [index + 1, caption]
			_add_action(caption, _select_choice.bind(index, choices[index]), index in refusal_indices)
		_link_choice_focus()
	_actions.visible = player_line or not _has_choices
	_set_controls_disabled(_overlay_open())
	if player_line:
		if text not in _recorded_line_variants:
			_append_history(GameSession.player_name(), text)
			_recorded_line_variants.append(text)
		_show_actions()
		_focus_first_action()
		return

	_player_reply.dismiss()
	_focus_first_action()
	_start_typewriter(text)


func request_advance() -> bool:
	if _overlay_open():
		return false
	if _typing != null:
		_typing.kill()
		_complete_typewriter()
		return true
	if _has_choices:
		return false
	if _player_line:
		if _player_reply.reveal_next_page():
			return true
	else:
		var bar := _line_scroll.get_v_scroll_bar()
		var bottom := ceili(bar.max_value - bar.page)
		if bar.visible and _line_scroll.scroll_vertical < bottom:
			var page := floori(_line_scroll.size.y - _line.get_line_height())
			_line_scroll.scroll_vertical = mini(bottom, _line_scroll.scroll_vertical + maxi(1, page))
			return true
	GameAudio.play(&"click")
	advance_requested.emit()
	return true


func reveal_current_line() -> void:
	if _typing != null:
		_typing.kill()
		_complete_typewriter()
	_focus_first_action()


func handle_choice_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	if not _has_choices or _typing != null or _overlay_open():
		return false
	var index := int(event.keycode) - KEY_1
	if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
		index = int(event.keycode) - KEY_KP_1
	if index < 0 or index >= mini(MAX_NUMBERED_CHOICES, _actions.get_child_count()):
		return false
	var choice: Button = _actions.get_child(index)
	choice.pressed.emit()
	return true


func dismiss_overlay() -> bool:
	if _exit_prompt.visible:
		_hide_exit_prompt()
	elif _history_panel.visible:
		_hide_history()
	elif _shift_prompt.visible:
		if not _confirm_shift.disabled:
			dismiss_shift_prompt()
	else:
		return false
	return true


func _on_text_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		request_advance()


func _start_typewriter(text: String) -> void:
	if text.is_empty():
		_complete_typewriter()
		return
	var elapsed := 0.0
	_reveal_times.resize(text.length())
	for index in text.length():
		elapsed += CHARACTER_INTERVAL
		_reveal_times[index] = elapsed
		if index < text.length() - 1:
			var character := text[index]
			if character in SENTENCE_BREAKS:
				elapsed += 0.11
			elif character in PHRASE_BREAKS:
				elapsed += 0.045
	_typing = create_tween()
	_typing.tween_method(_reveal_text, 0.0, elapsed, elapsed)
	_typing.finished.connect(_complete_typewriter)
	if _overlay_open():
		_typing.pause()


func _reveal_text(elapsed: float) -> void:
	var visible_count := _line.visible_characters
	while visible_count < _reveal_times.size() and _reveal_times[visible_count] <= elapsed:
		visible_count += 1
	if visible_count > _line.visible_characters:
		GameAudio.typewriter(_is_narration)
	_line.visible_characters = visible_count


func _complete_typewriter() -> void:
	_typing = null
	_line.visible_characters = -1
	if _line.text not in _recorded_line_variants:
		_append_history(_speaker.text, _line.text)
		_recorded_line_variants.append(_line.text)
	_show_actions()


func _show_actions() -> void:
	if not _has_choices:
		var advance_button: Button = _actions.get_child(0)
		advance_button.tooltip_text = "继续" if _has_next else "结束对话"
	_actions.show()
	if not _actions_revealed:
		_actions_revealed = true
		_action_motion = create_tween().set_trans(Tween.TRANS_SINE)
		if _has_choices:
			_actions.modulate.a = 0.55
			_action_motion.tween_property(_actions, "modulate:a", 1.0, 0.12)
		else:
			_action_motion.tween_property(_actions, "modulate", Color(1.18, 1.18, 1.18, 1.0), 0.13)
			_action_motion.tween_property(_actions, "modulate", Color.WHITE, 0.23)
		_action_motion.finished.connect(func() -> void: _action_motion = null)
	var focus := get_viewport().gui_get_focus_owner()
	if not _overlay_open() and (focus == null or not is_ancestor_of(focus)):
		_focus_first_action()


func _select_choice(index: int, caption: String) -> void:
	GameAudio.play(&"confirm")
	_append_history(GameSession.player_name(), caption)
	choice_selected.emit(index)


func show_shift_prompt() -> void:
	if not _shift_available or _overlay_open():
		return

	_begin_overlay()
	_shift_prompt.show()
	Motion.reveal($ShiftPrompt/PromptPanel)
	_cancel_shift.grab_focus()


func dismiss_shift_prompt() -> void:
	_shift_prompt.hide()
	_confirm_shift.disabled = false
	_cancel_shift.disabled = false
	_end_overlay()


func _confirm_world_shift() -> void:
	_confirm_shift.disabled = true
	_cancel_shift.disabled = true
	shift_confirmed.emit()


func _show_history() -> void:
	GameAudio.play(&"page")
	_begin_overlay()
	%EmptyHistory.visible = _history_log.get_total_character_count() == 0
	_history_panel.show()
	Motion.reveal($HistoryPanel/HistoryBook)
	_history_log.scroll_to_line.call_deferred(maxi(0, _history_log.get_line_count() - 1))
	_history_close.grab_focus()


func _hide_history() -> void:
	_history_panel.hide()
	_end_overlay()


func _show_exit_prompt() -> void:
	_begin_overlay()
	_exit_prompt.present(_inner_art, "退出对话？", "退出后不保留当前对话进度。", "确认退出", "继续对话")


func _hide_exit_prompt() -> void:
	_exit_prompt.hide()
	_end_overlay()


func _overlay_open() -> bool:
	return _history_panel.visible or _shift_prompt.visible or _exit_prompt.visible


func _begin_overlay() -> void:
	_focus_before_overlay = get_viewport().gui_get_focus_owner()
	if _typing != null:
		_typing.pause()
	_player_reply.set_suspended(true)
	_set_controls_disabled(true)


func _end_overlay() -> void:
	_set_controls_disabled(false)
	_player_reply.set_suspended(false)
	if _typing != null:
		_typing.play()
	if is_instance_valid(_focus_before_overlay) and _focus_before_overlay.is_visible_in_tree():
		_focus_before_overlay.grab_focus()
	else:
		_focus_first_action()
	_focus_before_overlay = null


func _set_controls_disabled(disabled: bool) -> void:
	_shift_button.disabled = disabled
	_history_button.disabled = disabled
	_close_button.disabled = disabled
	_skip_button.disabled = disabled
	for action: Button in _actions.get_children():
		action.disabled = disabled


func _append_history(speaker_name: String, text: String) -> void:
	if _history_log.get_total_character_count() > 0:
		_history_log.add_text("\n\n")
	if not speaker_name.is_empty():
		_history_log.push_color(Color("#c3adf8") if _inner_art else Color("#ffcf7c"))
		_history_log.add_text(speaker_name)
		_history_log.pop()
		_history_log.add_text("\n")
	_history_log.add_text(text)


func _fit_line_panel() -> void:
	# Reserve the scroll bar's gutter so a compact line cannot oscillate between two wraps.
	var width := _panel.size.x + _line_scroll.offset_right - _line_scroll.offset_left - 10.0
	var content_height := PlayerReply.wrapped_height(_line, width)
	var compact_height := _panel.offset_bottom - _panel_top + _line_scroll.offset_bottom - _line_scroll.offset_top
	_set_panel_growth(clampf(ceilf(content_height - compact_height), 0.0, MAX_PANEL_GROWTH))


func _set_panel_growth(growth: float) -> void:
	_panel.offset_top = _panel_top - growth
	_speaker_plate.offset_top = _plate_top - growth
	_speaker_plate.offset_bottom = _plate_bottom - growth


func _layout_actions(choice_count: int, has_background: bool) -> void:
	_actions.columns = 1 if choice_count <= 4 else (2 if choice_count <= 12 else 3)
	if choice_count == 0:
		_actions.offset_left = _continue_left if has_background else _player_reply.continue_x()
		_actions.offset_right = _actions.offset_left + _continue_right - _continue_left
		_actions.offset_top = _continue_top if has_background else -164.0
		_actions.offset_bottom = _continue_bottom if has_background else -153.0
		return
	_actions.offset_left = 281.0
	_actions.offset_right = 459.0 if _actions.columns == 1 else 617.0
	var choice_floor := minf(-132.0, _panel.offset_top - 17.0) if has_background else -146.0
	_actions.offset_top = choice_floor
	_actions.offset_bottom = choice_floor


func _add_action(caption: String, callback: Callable, refusal := false) -> void:
	var button := Button.new()
	button.text = caption if _has_choices else ""
	button.tooltip_text = "" if _has_choices else caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 23.0 if _has_choices else 11.0
	button.theme_type_variation = &"DialogueAction"
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _has_choices:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override(&"font_size", 11)
	button.set_meta(&"refusal", refusal)
	_skin_action(button, refusal)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	_actions.add_child(button)


func _skin_action(button: Button, refusal: bool) -> void:
	var folder := Art.world_folder(_inner_art)
	if not _has_choices:
		var art := "new_hud/" + folder + "/dialogue_next_"
		Art.button(button, [art + "normal", art + "hover", art + "pressed"], 0, Vector4.ZERO)
		Art.button_focus(button, _inner_art)
		return
	Art.button_family(button, "info/" + folder + "/button_", 4, Vector4(8, 3, 7, 3))
	Art.button_text(button, Art.INNER_LIGHT if _inner_art else Color("#302219"))
	Art.button_focus(button, _inner_art)
	if refusal:
		var refusal_colour := Color("#ffb7b7") if _inner_art else Color("#9f3029")
		for slot in [&"font_color", &"font_focus_color", &"font_hover_color",
				&"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(slot, refusal_colour)


func _link_choice_focus() -> void:
	var options := _actions.get_children()
	for index in options.size():
		var button: Button = options[index]
		var column := index % _actions.columns
		var first_in_column := column
		var last_in_column := column + floori(float(options.size() - 1 - column) / _actions.columns) * _actions.columns
		var above := index - _actions.columns if index > first_in_column else last_in_column
		var below := index + _actions.columns if index < last_in_column else first_in_column
		button.focus_neighbor_top = button.get_path_to(options[above])
		button.focus_neighbor_bottom = button.get_path_to(options[below])
		button.focus_neighbor_left = button.get_path_to(options[posmod(index - 1, options.size())])
		button.focus_neighbor_right = button.get_path_to(options[(index + 1) % options.size()])


func _focus_first_action() -> void:
	if _actions.visible and not _overlay_open():
		_actions.get_child(0).grab_focus()
