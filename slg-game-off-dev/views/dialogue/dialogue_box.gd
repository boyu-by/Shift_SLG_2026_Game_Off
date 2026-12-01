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
const SPEAKER_PLATE_WIDTH := 86.0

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
var _pages := PackedStringArray()
var _page := 0
var _full_text := ""
var _has_next := false
var _is_narration := false
var _player_line := false
var _shift_available := true
var _shift_preview := false
var _shift_ends_dialogue := false
var _cinematic := false
var _inner_art := false
var _recorded_line_variants: Array[String] = []

@onready var _speaker: Label = %Speaker
@onready var _portrait_slot: Control = $PortraitClip
@onready var _portrait: TextureRect = %Portrait
@onready var _panel: Panel = $Panel
@onready var _speaker_plate: PanelContainer = $SpeakerPlate
@onready var _toolbar: HBoxContainer = $Toolbar
@onready var _line: Label = %Line
@onready var _player_reply: PlayerReply = $PlayerReply
@onready var _actions: GridContainer = %Actions
@onready var _next_button: Button = %NextPage
@onready var _next_home := _next_button.position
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
	_next_button.pressed.connect(request_advance)
	SceneRouter.world_changed.connect(_skin_world)
	_skin_world(SceneRouter.current_world)
	_shift_button.visible = _shift_available


func _exit_tree() -> void:
	get_tree().call_group(&"game_hud", &"set_dialogue_open", false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and is_node_ready() and get_viewport().gui_get_focus_owner() == null:
		_focus_first_action()


func set_speaker(display_name: String) -> void:
	_speaker.text = display_name
	_speaker.tooltip_text = display_name
	_speaker_plate.visible = not display_name.is_empty()
	if not _speaker_plate.visible:
		return
	var toolbar_width := maxf(_toolbar.size.x, _toolbar.get_combined_minimum_size().x)
	var max_width := _speaker_plate.offset_right - _toolbar.offset_left - toolbar_width - 12.0
	var padding := _speaker_plate.get_theme_stylebox(&"panel").get_minimum_size().x + 6.0
	var font := _speaker.get_theme_font(&"font")
	var scale := 12
	var text_width := font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, scale).x
	while scale > 9 and text_width + padding > max_width:
		scale -= 1
		text_width = font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, scale).x
	var width := clampf(ceilf(text_width + padding), SPEAKER_PLATE_WIDTH, maxf(SPEAKER_PLATE_WIDTH, max_width))
	_speaker_plate.offset_left = _speaker_plate.offset_right - width
	_speaker.add_theme_font_size_override(&"font_size", scale)


func restore_previous_line(display_name: String, portrait: Texture2D, text: String) -> void:
	set_speaker(display_name)
	set_portrait(portrait)
	var pages := PlayerReply.paginate(_line, text)
	_line.text = pages[-1]
	_line.visible_characters = -1


func set_portrait(portrait: Texture2D) -> void:
	if _cinematic or (portrait != null and portrait == _mirror_counterpart):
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


func set_shift_available(available: bool, preview := false) -> void:
	_shift_available = available
	_shift_preview = preview
	if not is_node_ready():
		return
	_shift_button.visible = available or preview
	_shift_button.disabled = not available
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


func use_cinematic_layout() -> void:
	_cinematic = true
	_portrait_slot.hide()
	_panel.offset_left = 132.0
	_panel.offset_right = 508.0
	_panel.offset_bottom = -14.0
	var text_area: Control = $Panel/TextArea
	text_area.offset_left = 14.0
	text_area.offset_top = 7.0
	text_area.offset_right = -14.0
	text_area.offset_bottom = -21.0
	_toolbar.offset_left = 132.0
	_speaker_plate.offset_right = 508.0
	_next_home = Vector2(482, size.y - 31.0)
	_skin_world(SceneRouter.current_world)


func _uses_reply_bubble() -> bool:
	return _player_line and not _cinematic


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
	var transcript := StyleBoxFlat.new()
	transcript.bg_color = Color("#241e34") if _inner_art else Color("#50382b")
	transcript.border_color = Color("#625180") if _inner_art else Color("#a88157")
	transcript.set_border_width_all(1)
	transcript.set_corner_radius_all(3)
	transcript.anti_aliasing = false
	transcript.set_content_margin_all(8.0)
	_history_log.get_parent().add_theme_stylebox_override(&"panel", transcript)
	Art.button_family(_history_close, info + "button_")
	Art.button_text(_history_close, text_colour)
	Art.button_focus(_history_close, _inner_art)
	var shift_panel: PanelContainer = $ShiftPrompt/PromptPanel
	Art.panel(shift_panel, info + "float_confirm", 8, Vector4(16, 12, 16, 13))
	Art.button_family(_confirm_shift, info + "button_")
	Art.button_family(_cancel_shift, info + "button_")
	var shift_text := Art.INNER_LIGHT if _inner_art else Art.INK
	var target_world := SceneRouter.World.SURFACE if _inner_art else SceneRouter.World.INNER
	$ShiftPrompt/PromptPanel/Content/Title.text = tr("翻转到%s？") % tr(SceneRouter.world_name(target_world))
	for button: Button in [_confirm_shift, _cancel_shift]:
		Art.button_text(button, shift_text)
		Art.button_focus(button, _inner_art)
	for label: Label in [$ShiftPrompt/PromptPanel/Content/Title, %ShiftMessage]:
		label.add_theme_color_override(&"font_color", shift_text)
	var art := "new_hud/" + folder + "/"
	var backdrop := Art.frame(art + "dialogue_panel", 0, Vector4.ZERO)
	var source := backdrop.texture.get_size()
	var height := (_panel.offset_right - _panel.offset_left) * source.y / source.x
	if _cinematic:
		height = 62.0
		var strip := StyleBoxFlat.new()
		strip.bg_color = Color("#242139ed")
		strip.border_color = Color("#7b7390")
		strip.set_border_width_all(1)
		strip.set_corner_radius_all(3)
		strip.anti_aliasing = false
		_panel.add_theme_stylebox_override(&"panel", strip)
	else:
		_panel.add_theme_stylebox_override(&"panel", backdrop)
	_panel.offset_top = _panel.offset_bottom - height
	var lift := _panel_top - _panel.offset_top
	_speaker_plate.offset_top = _plate_top - lift
	_speaker_plate.offset_bottom = _plate_bottom - lift
	_layout_actions(_actions.get_child_count(), _panel.visible)
	Art.panel($SpeakerPlate, art + "dialogue_name", 0, Vector4(6, 8, 7, 3))
	Art.button_family(_shift_button, info + "button_", 4, Vector4(5, 1, 5, 1))
	Art.button_text(_shift_button, shift_text)
	Art.button_focus(_shift_button, _inner_art)
	Art.badge(_history_button, art + "dialogue_history", _inner_art)
	Art.badge(_close_button, art + "dialogue_close", _inner_art)
	Art.button_family(_skip_button, info + "button_", 4, Vector4(4, 1, 4, 1))
	Art.button_text(_skip_button, shift_text)
	Art.button_focus(_skip_button, _inner_art)
	$Shade.color = Color(0.09, 0.075, 0.16, 0.23) if _inner_art else Color(0.1, 0.066, 0.039, 0.19)
	_line.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art or _cinematic else Color("#20150f"))
	_speaker.add_theme_color_override(&"font_color", Art.INNER_LIGHT if _inner_art else Color("#fff0cf"))
	_player_reply.skin_world(_inner_art)
	var next_art := art + "dialogue_next_"
	Art.button(_next_button, [next_art + "normal", next_art + "hover", next_art + "pressed"], 0, Vector4.ZERO)
	Art.button_focus(_next_button, _inner_art)
	for action: Button in _actions.get_children():
		_skin_action(action, action.get_meta(&"refusal", false))

func set_shift_ends_dialogue(ends_dialogue: bool) -> void:
	_shift_ends_dialogue = ends_dialogue
	if ends_dialogue:
		%ShiftMessage.text = "%s\n%s" % [tr("两个世界里的说法可能不同。"), tr("这段对话会中断，请翻转回原世界继续。")]
	else:
		%ShiftMessage.text = "两个世界里的说法可能不同。"


func refresh_language() -> void:
	_skin_world(SceneRouter.current_world)
	_player_reply.refresh_player_name()
	set_shift_ends_dialogue(_shift_ends_dialogue)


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
	if not refresh_current:
		_recorded_line_variants.clear()
	_has_choices = not choices.is_empty()
	_has_next = has_next
	_player_line = player_line
	_full_text = text
	_page = 0

	for action in _actions.get_children():
		_actions.remove_child(action)
		action.queue_free()

	if _uses_reply_bubble():
		_pages = _player_reply.pages_for(text)
	else:
		_player_reply.dismiss()
		if player_line:
			set_speaker(PlayerReply.display_player_name())
		_pages = PlayerReply.paginate(_line, text)

	var has_background := not _uses_reply_bubble() or not _line.text.is_empty()
	_panel.visible = has_background
	_layout_actions(choices.size(), has_background)
	for index in choices.size():
		var caption := choices[index]
		if index < MAX_NUMBERED_CHOICES:
			caption = "%d. %s" % [index + 1, caption]
		_add_choice(caption, _select_choice.bind(index, choices[index]), index in refusal_indices)
	_link_choice_focus()
	_set_controls_disabled(_overlay_open())
	_show_page()


func _last_page() -> bool:
	return _page == _pages.size() - 1


func _show_page() -> void:
	if _action_motion != null:
		_action_motion.kill()
		_action_motion = null
	_actions_revealed = false
	_actions.hide()
	_next_button.show()
	_next_button.modulate = Color(1.0, 1.0, 1.0, 0.54)
	_next_button.tooltip_text = tr("显示全文")
	var text := _pages[_page]
	if _uses_reply_bubble():
		_player_reply.present(text, not _last_page() or not _has_choices)
		_complete_page()
		return
	_line.text = text
	_line.visible_characters = 0
	_focus_first_action()
	_start_typewriter(text)


func request_advance() -> bool:
	if _overlay_open():
		return false
	if _typing != null:
		_typing.kill()
		_complete_page()
		return true
	if not _last_page():
		GameAudio.play(&"click")
		_page += 1
		_show_page()
		return true
	if _has_choices:
		return false
	GameAudio.play(&"click")
	advance_requested.emit()
	return true


func reveal_current_line() -> void:
	if _typing != null:
		_typing.kill()
		_typing = null
	if not _last_page():
		_page = _pages.size() - 1
		if _uses_reply_bubble():
			_player_reply.present(_pages[_page], not _has_choices)
		else:
			_line.text = _pages[_page]
	_complete_page()


func handle_choice_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	if not _actions.visible or _overlay_open():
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
		_complete_page()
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
	_typing.finished.connect(_complete_page)
	if _overlay_open():
		_typing.pause()


func _reveal_text(elapsed: float) -> void:
	var visible_count := _line.visible_characters
	while visible_count < _reveal_times.size() and _reveal_times[visible_count] <= elapsed:
		visible_count += 1
	if visible_count > _line.visible_characters:
		GameAudio.typewriter(_is_narration)
	_line.visible_characters = visible_count


func _complete_page() -> void:
	_typing = null
	_line.visible_characters = -1
	if _last_page() and _full_text not in _recorded_line_variants:
		var author := PlayerReply.display_player_name() if _player_line else _speaker.text
		_append_history(author, _full_text)
		_recorded_line_variants.append(_full_text)
	var show_choices := _last_page() and _has_choices
	_actions.visible = show_choices
	_next_button.visible = not show_choices
	if not show_choices:
		_next_button.tooltip_text = tr("下一页") if not _last_page() else tr("继续" if _has_next else "结束对话")
	if not _actions_revealed:
		_actions_revealed = true
		_action_motion = create_tween().set_trans(Tween.TRANS_SINE)
		var control: Control = _actions if show_choices else _next_button
		control.modulate = Color(1.0, 1.0, 1.0, 0.55)
		_action_motion.tween_property(control, "modulate", Color.WHITE, 0.13)
		_action_motion.finished.connect(func() -> void: _action_motion = null)
	var focus := get_viewport().gui_get_focus_owner()
	if not _overlay_open() and (focus == null or not is_ancestor_of(focus) or not focus.is_visible_in_tree()):
		_focus_first_action()


func _select_choice(index: int, caption: String) -> void:
	GameAudio.play(&"confirm")
	_append_history(PlayerReply.display_player_name(), caption)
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
	_exit_prompt.present(_inner_art, tr("退出对话？"), tr("退出后不保留当前对话进度。"), tr("确认退出"), tr("继续对话"))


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
	_shift_button.disabled = disabled or _shift_preview
	_history_button.disabled = disabled
	_close_button.disabled = disabled
	_skip_button.disabled = disabled
	_next_button.disabled = disabled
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


func _layout_actions(choice_count: int, has_background: bool) -> void:
	_toolbar.offset_top = _panel.offset_top + _toolbar_top - _panel_top if has_background else -139.0
	_toolbar.offset_bottom = _toolbar.offset_top + _toolbar_bottom - _toolbar_top
	_actions.columns = 1 if choice_count <= 5 else 2
	# Keep NPC choices beside the portrait and player choices beside the speech bubble.
	var beside_reply := _uses_reply_bubble() and choice_count <= 5
	_actions.offset_left = 292.0 if beside_reply else 134.0
	_actions.offset_right = 472.0
	var choice_floor := minf(-147.0, _panel.offset_top - 18.0) if has_background else -146.0
	_actions.offset_top = choice_floor
	_actions.offset_bottom = choice_floor
	_next_button.position = Vector2(_player_reply.continue_x(), size.y - 164.0) if _uses_reply_bubble() else _next_home


func _add_choice(caption: String, callback: Callable, refusal: bool) -> void:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 23.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.theme_type_variation = &"DialogueAction"
	button.add_theme_font_size_override(&"font_size", 11)
	button.set_meta(&"refusal", refusal)
	_skin_action(button, refusal)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	_actions.add_child(button)
	var spacing := _actions.get_theme_constant(&"h_separation")
	var button_width := (_actions.size.x - (_actions.columns - 1) * spacing) / _actions.columns
	var margin := button.get_theme_stylebox(&"normal").get_minimum_size()
	var paragraph := PlayerReply.wrap_text(
		caption, button.get_theme_font(&"font"), button.get_theme_font_size(&"font_size"), button_width - margin.x
	)
	button.custom_minimum_size.y = maxf(23.0, ceilf(paragraph.get_size().y + margin.y))


func _skin_action(button: Button, refusal: bool) -> void:
	var folder := Art.world_folder(_inner_art)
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
	if _overlay_open():
		return
	if _actions.visible:
		_actions.get_child(0).grab_focus()
	elif _next_button.visible:
		_next_button.grab_focus()
