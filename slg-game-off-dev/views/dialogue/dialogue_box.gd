extends Control

signal advance_requested
signal choice_selected(index: int)
signal player_reply_finished
signal shift_confirmed
signal close_requested

const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const Art := preload("res://views/ui/ui_art.gd")
const PlayerReply := preload("res://views/dialogue/player_reply.gd")
const CONTINUE_ARROW_PATH := "res://views/dialogue/continue_arrow.tres"
const INNER_CONTINUE_ARROW_PATH := "res://views/dialogue/inner_continue_arrow.tres"
const CHARACTER_INTERVAL := 1.0 / 44.0
const PHRASE_BREAKS := "，、；：,;:"
const SENTENCE_BREAKS := "。！？…!?\n"
const MAX_NUMBERED_CHOICES := 9
const MIRROR_PANEL_HALF_WIDTH := 193.0

var _npc_name: String
var _focus_before_overlay: Control
var _typing: Tween
var _portrait_motion: Tween
var _reveal_times := PackedFloat32Array()
var _player_line := false
var _has_choices := false
var _has_next := false
var _shift_available := true
var _inner_art := false
var _mirror_layout := false
var _recorded_line_variants: Array[String] = []

@onready var _speaker: Label = %Speaker
@onready var _portrait: TextureRect = %Portrait
@onready var _line: Label = %Line
@onready var _line_scroll: ScrollContainer = %LineScroll
@onready var _player_reply: PlayerReply = $PlayerReply
@onready var _action_scroll: ScrollContainer = %ActionScroll
@onready var _actions: VBoxContainer = %Actions
@onready var _history_button: Button = %OpenHistory
@onready var _close_button: Button = %CloseDialogue
@onready var _history_panel: Control = %HistoryPanel
@onready var _history_log: RichTextLabel = %HistoryLog
@onready var _history_close: Button = %CloseHistory
@onready var _shift_button: Button = %ShiftDialogue
@onready var _shift_prompt: Control = %ShiftPrompt
@onready var _cancel_shift: Button = %CancelShift
@onready var _confirm_shift: Button = %ConfirmShift
@onready var _exit_prompt: ConfirmationPanel = %ExitPrompt


func _ready() -> void:
	_player_reply.finished.connect(player_reply_finished.emit)
	_history_button.pressed.connect(_show_history)
	_history_close.pressed.connect(_hide_history)
	_close_button.pressed.connect(_show_exit_prompt)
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


func set_speaker(display_name: String) -> void:
	_npc_name = display_name
	_speaker.text = display_name


func set_portrait(portrait: Texture2D) -> void:
	if _portrait.texture == portrait:
		return
	if _portrait_motion != null:
		_portrait_motion.kill()
		_portrait_motion = null
	_portrait.texture = portrait
	if portrait == null:
		return
	var is_small_sprite := portrait.get_width() <= 64 and portrait.get_height() <= 64
	_portrait.texture_filter = (
		Control.TEXTURE_FILTER_NEAREST if is_small_sprite else Control.TEXTURE_FILTER_LINEAR
	)
	_portrait.modulate.a = 0.0
	_portrait.position.x = -6.0
	_portrait_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_portrait_motion.tween_property(_portrait, "modulate:a", 1.0, 0.16)
	_portrait_motion.tween_property(_portrait, "position:x", 0.0, 0.16)


func set_shift_available(available: bool) -> void:
	_shift_available = available
	if not is_node_ready():
		return
	_shift_button.visible = available
	if not available and _shift_prompt.visible:
		dismiss_shift_prompt()


func reserve_mirror_space() -> void:
	# Center the panel between the speaker portrait and the task column.
	_mirror_layout = true
	var panel := $Panel as Control
	var top_shift := -125.0 - panel.offset_top
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -MIRROR_PANEL_HALF_WIDTH
	panel.offset_top += top_shift
	panel.offset_right = MIRROR_PANEL_HALF_WIDTH

	var speaker_plate := $SpeakerPlate as Control
	var speaker_width := speaker_plate.size.x
	speaker_plate.anchor_left = 0.5
	speaker_plate.anchor_right = 0.5
	speaker_plate.offset_left = panel.offset_left - 7.0
	speaker_plate.offset_right = speaker_plate.offset_left + speaker_width
	speaker_plate.offset_top += top_shift
	speaker_plate.offset_bottom += top_shift

	# Keep the usual portrait height and baseline, with room beside the panel.
	$PortraitClip.offset_left = 2.0
	$PortraitClip.offset_right = 124.0
	var toolbar_inset: float = $Toolbar.offset_right - 408.0
	$Toolbar.offset_left -= toolbar_inset
	$Toolbar.offset_top += top_shift
	$Toolbar.offset_right -= toolbar_inset
	$Toolbar.offset_bottom += top_shift
	_action_scroll.anchor_left = 0.5
	_action_scroll.anchor_right = 0.5
	_action_scroll.offset_right = panel.offset_right - 9.0
	_line_scroll.offset_right = -16.0
	_line.add_theme_constant_override(&"line_spacing", 1)
	_skin_dialogue_panel()
	_update_line_insets()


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
	var shift_panel: PanelContainer = $ShiftPrompt/PromptPanel
	Art.panel(shift_panel, info + "float_confirm", 8, Vector4(16, 12, 16, 13))
	Art.button_family(_confirm_shift, info + "button_")
	Art.button_family(_cancel_shift, info + "button_")
	var shift_text := Art.INNER_LIGHT if _inner_art else Art.INK
	for button: Button in [_confirm_shift, _cancel_shift]:
		Art.button_text(button, shift_text)
	for label: Label in [$ShiftPrompt/PromptPanel/Content/Title, %ShiftMessage]:
		label.add_theme_color_override(&"font_color", shift_text)
	_skin_dialogue_panel()
	if _inner_art:
		Art.panel($SpeakerPlate, "inner/dialogue-long-idle", 0, Vector4(7, 4, 25, 4))
		Art.button(_shift_button, ["inner/shift-idle", "inner/shift-hover"], 0, Vector4.ZERO)
		Art.button(_history_button, ["inner/history-idle", "inner/history-hover"], 0, Vector4.ZERO)
		Art.button(_close_button, ["inner/close-idle", "inner/close-hover"], 0, Vector4.ZERO)
	else:
		$SpeakerPlate.remove_theme_stylebox_override(&"panel")
		for button: Button in [_shift_button, _history_button, _close_button]:
			for state in Art.STATES:
				button.remove_theme_stylebox_override(state)
	_update_line_insets()
	_line.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art else Color("#3a281b"))
	_speaker.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art else Color("#fbe0ad"))
	for action: Button in _actions.get_children():
		_skin_action(action, action.get_meta(&"refusal", false))
		if action.icon != null:
			action.icon = _continue_icon()


func _skin_dialogue_panel() -> void:
	if not _inner_art:
		$Panel.remove_theme_stylebox_override(&"panel")
		return
	var paper := Art.frame("inner/dialogue-paper", 0, Vector4.ZERO)
	if _mirror_layout:
		# Stretch the writing area while keeping the side ornaments in proportion.
		paper = paper.duplicate() as StyleBoxTexture
		paper.texture_margin_left = 88.0
		paper.texture_margin_right = 16.0
	$Panel.add_theme_stylebox_override(&"panel", paper)


func _continue_icon() -> Texture2D:
	return load(INNER_CONTINUE_ARROW_PATH if _inner_art else CONTINUE_ARROW_PATH) as Texture2D


func set_shift_ends_dialogue(ends_dialogue: bool) -> void:
	if ends_dialogue:
		%ShiftMessage.text += "\n这段对话会中断，请切回原世界继续。"


func show_line(
	text: String,
	player_line: bool,
	choices: Array[String],
	has_next: bool,
	refusal_indices: Array[int] = [],
	refresh_current := false,
) -> void:
	if _typing != null:
		_typing.kill()
		_typing = null
	_player_line = player_line
	_has_choices = not choices.is_empty()
	_has_next = has_next
	if not refresh_current:
		_recorded_line_variants.clear()
	_speaker.text = "我" if player_line else _npc_name
	_player_reply.dismiss()
	_line.text = text
	_line.visible_characters = 0
	_line_scroll.scroll_vertical = 0

	for action in _actions.get_children():
		_actions.remove_child(action)
		action.queue_free()

	_layout_actions(_has_choices)
	if choices.is_empty():
		_add_action("显示全文", request_advance)
	else:
		for index in choices.size():
			var caption := choices[index]
			if index < MAX_NUMBERED_CHOICES:
				caption = "%d. %s" % [index + 1, caption]
			_add_action(caption, _select_choice.bind(index, choices[index]), index in refusal_indices)
		_link_choice_focus()
	_action_scroll.visible = not _has_choices
	_set_controls_disabled(_overlay_open())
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
	advance_requested.emit()
	return true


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
	_line.visible_characters = visible_count


func _complete_typewriter() -> void:
	_typing = null
	_line.visible_characters = -1
	if _player_line:
		_player_reply.present(_line.text, _has_choices)
	if not _player_line and _line.text not in _recorded_line_variants:
		_append_history(_speaker.text, _line.text)
		_recorded_line_variants.append(_line.text)
	if not _has_choices:
		var advance_button: Button = _actions.get_child(0)
		advance_button.text = "继续" if _has_next else "结束对话"
		if _has_next:
			advance_button.icon = _continue_icon()
	_action_scroll.show()
	var focus := get_viewport().gui_get_focus_owner()
	if not _overlay_open() and (focus == null or not is_ancestor_of(focus)):
		_focus_first_action()


func _select_choice(index: int, caption: String) -> void:
	_append_history("我", caption)
	choice_selected.emit(index)


func show_shift_prompt() -> void:
	if not _shift_available or _overlay_open():
		return

	_begin_overlay()
	_shift_prompt.show()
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
	_begin_overlay()
	%EmptyHistory.visible = _history_log.get_total_character_count() == 0
	_history_panel.show()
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
	for action: Button in _actions.get_children():
		action.disabled = disabled


func _append_history(speaker_name: String, text: String) -> void:
	if _history_log.get_total_character_count() > 0:
		_history_log.add_text("\n\n")
	_history_log.push_color(Color("#c3adf8") if _inner_art else Color("#ffcf7c"))
	_history_log.add_text(speaker_name)
	_history_log.pop()
	_history_log.add_text("\n" + text)


func _layout_actions(has_choices: bool) -> void:
	_action_scroll.offset_left = _action_scroll.offset_right - (250.0 if has_choices else 147.0)
	_action_scroll.offset_top = -310.0 if has_choices else (-45.0 if _mirror_layout else -48.0)
	_action_scroll.offset_bottom = -202.0 if has_choices else (-17.0 if _mirror_layout else -20.0)
	_line_scroll.offset_bottom = _line_bottom(has_choices)
	_action_scroll.scroll_vertical = 0


func _line_bottom(has_choices: bool) -> float:
	if has_choices:
		return -30.0 if _inner_art else -20.0
	if _mirror_layout:
		return -34.0
	return -38.0


func _update_line_insets() -> void:
	if _mirror_layout:
		_line_scroll.offset_left = 100.0 if _inner_art else 34.0
		_line_scroll.offset_top = 16.0
	else:
		_line_scroll.offset_left = 106.0 if _inner_art else 27.0
		_line_scroll.offset_top = 32.0 if _inner_art else 27.0
	_line_scroll.offset_bottom = _line_bottom(_has_choices)


func _add_action(caption: String, callback: Callable, refusal := false) -> void:
	var button := Button.new()
	button.text = caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 27.0
	button.theme_type_variation = &"DialogueAction"
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _has_choices:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta(&"refusal", refusal)
	_skin_action(button, refusal)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	_actions.add_child(button)


func _skin_action(button: Button, refusal: bool) -> void:
	if _inner_art:
		var prefix := "inner/dialogue-button-" if _has_choices else "inner/dialogue-long-"
		Art.button(button, [prefix + "idle", prefix + "hover"], 5, Vector4(10, 4, 17, 4))
		Art.button_text(button, Art.INNER_LIGHT)
	else:
		for state in Art.STATES:
			button.remove_theme_stylebox_override(state)
		for colour in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color",
				&"font_hover_pressed_color", &"font_disabled_color"]:
			button.remove_theme_color_override(colour)
	if refusal:
		var refusal_colour := Color("#ffb7b7") if _inner_art else Color("#9f3029")
		for slot in [&"font_color", &"font_focus_color", &"font_hover_color",
				&"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(slot, refusal_colour)


func _link_choice_focus() -> void:
	var options := _actions.get_children()
	for index in options.size():
		var button: Button = options[index]
		button.focus_neighbor_top = button.get_path_to(options[posmod(index - 1, options.size())])
		button.focus_neighbor_bottom = button.get_path_to(options[(index + 1) % options.size()])


func _focus_first_action() -> void:
	if _action_scroll.visible and not _overlay_open():
		_actions.get_child(0).grab_focus()
