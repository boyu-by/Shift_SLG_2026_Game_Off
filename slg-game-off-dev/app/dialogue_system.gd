extends Node

signal dialogue_visibility_changed

const DialogueSession := preload("res://app/dialogue/dialogue_session.gd")
const DialogueData := preload("res://app/dialogue/dialogue_data.gd")
const DialogueBox := preload("res://views/dialogue/dialogue_box.gd")
const BOX_SCENE_PATH := "res://views/dialogue/dialogue_box.tscn"

var _session: DialogueSession
var _box: DialogueBox
var _facility_id: StringName
var _world: int
var _dialogue_id: StringName
var _facts: Dictionary
var _definition: Dictionary
var _locale: String
var _on_finished: Callable
var _shift_ends_dialogue := false
var _allow_shift := true
var _instant_shift := false
var _on_line: Callable
var _on_cancel: Callable
var _on_choice: Callable
var _on_shift: Callable
var _finish_on_choice := false


func start(
	dialogue_id: StringName, facility_id: StringName, world: int,
	facts: Dictionary = {}, on_finished := Callable(), shift_ends_dialogue := false,
	options: Dictionary = {},
) -> bool:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return false

	var locale := TranslationServer.get_locale()
	var session := DialogueData.load_session(dialogue_id, world, facts, locale)
	if session == null:
		return false
	return _mount_dialogue(session, dialogue_id, facility_id, world, facts, locale, on_finished, shift_ends_dialogue, options)


func start_definition(
	definition: Dictionary, facility_id: StringName, world: int,
	on_finished := Callable(), options: Dictionary = {},
) -> bool:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return false
	var locale := TranslationServer.get_locale()
	var session := DialogueData.create_session(definition, world, {}, locale)
	if session == null:
		return false
	return _mount_dialogue(session, &"", facility_id, world, {}, locale, on_finished, true, options, definition)


func _mount_dialogue(
	session: DialogueSession, dialogue_id: StringName, facility_id: StringName, world: int,
	facts: Dictionary, locale: String, on_finished: Callable, shift_ends_dialogue: bool, options: Dictionary,
	definition: Dictionary = {},
) -> bool:
	var box_scene := load(BOX_SCENE_PATH) as PackedScene
	if box_scene == null:
		return false

	_session = session
	_facility_id = facility_id
	_world = world
	_dialogue_id = dialogue_id
	_facts = facts.duplicate(true)
	_definition = definition.duplicate(true)
	_locale = locale
	_on_finished = on_finished
	_shift_ends_dialogue = shift_ends_dialogue
	_allow_shift = options.get("allow_shift", true) and GameSession.is_shift_enabled()
	_instant_shift = options.get("instant_shift", false)
	_on_line = options.get("on_line", Callable())
	_on_cancel = options.get("on_cancel", Callable())
	_on_choice = options.get("on_choice", Callable())
	_on_shift = options.get("on_shift", Callable())
	_finish_on_choice = options.get("finish_on_choice", false)
	session.seek_line(options.get("line", 0))
	_box = box_scene.instantiate() as DialogueBox
	_box.advance_requested.connect(_advance)
	_box.skip_requested.connect(_skip)
	_box.choice_selected.connect(_choose)
	_box.shift_confirmed.connect(_shift_during_dialogue)
	_box.close_requested.connect(_cancel_dialogue)
	UIManager.mount_modal(_box, _handle_modal_input)
	_box.set_shift_ends_dialogue(_shift_ends_dialogue)
	_box.set_shift_available(_allow_shift, dialogue_id == &"v2_p_controls")
	_box.set_cancel_available(options.get("allow_cancel", true))
	if facility_id == &"fusion":
		_box.use_cinematic_layout()
	if facility_id == &"mirror":
		var scene := get_tree().current_scene
		var counterpart: Texture2D
		if scene != null and scene.has_method(&"mirror_counterpart_portrait"):
			counterpart = scene.call(&"mirror_counterpart_portrait") as Texture2D
		_box.reserve_mirror_space(counterpart)
	_restore_player_background()
	_show_line()
	dialogue_visibility_changed.emit()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_open():
		_refresh_locale.call_deferred()


func _refresh_locale() -> void:
	var locale := TranslationServer.get_locale()
	if not is_open() or locale == _locale:
		return
	var session: DialogueSession
	if not _definition.is_empty():
		session = DialogueData.create_session(_definition, _world, _facts, locale)
	else:
		session = DialogueData.load_session(_dialogue_id, _world, _facts, locale)
	if session == null:
		return
	session.resume_at(_session)
	_session = session
	_locale = locale
	_box.refresh_language()
	_restore_player_background()
	_show_line(true, false)


func is_open() -> bool:
	return _box != null


func is_open_for(facility_id: StringName) -> bool:
	return is_open() and _facility_id == facility_id


func is_open_id(dialogue_id: StringName) -> bool:
	return is_open() and _dialogue_id == dialogue_id


func close() -> void:
	if not is_open():
		return

	var box := _box
	_box = null
	_session = null
	_facts = {}
	_definition = {}
	_on_finished = Callable()
	_on_line = Callable()
	_on_cancel = Callable()
	_on_choice = Callable()
	_on_shift = Callable()
	UIManager.unmount_modal(box)
	box.queue_free()
	dialogue_visibility_changed.emit()


func _cancel_dialogue() -> void:
	var cancelled := _on_cancel
	close()
	if cancelled.is_valid():
		cancelled.call()


func _show_line(refresh_current := false, call_line_hook := true) -> void:
	if call_line_hook and _on_line.is_valid():
		_on_line.call(_world, _session.current_line_index())
	var player_line := _session.is_player_line()
	if not player_line:
		_box.set_speaker(_with_player_name(_session.current_speaker_name()))
		_box.set_portrait(_session.portrait_for(_world))
	var labels := _session.option_labels()
	for index in labels.size():
		labels[index] = _with_player_name(labels[index])
	_box.show_line(
		_with_player_name(_session.current_text()),
		player_line,
		labels,
		_session.has_next_line(),
		_session.refusal_indices(),
		refresh_current,
		_session.is_narration(),
	)


func _advance() -> void:
	if _session.advance():
		_show_line()
	else:
		_finish_dialogue()


func _skip() -> void:
	if not is_open() or SceneRouter.is_changing_scene():
		return
	if not _session.has_choices():
		if not _session.skip_to_choice_or_end():
			_finish_dialogue()
			return
		_restore_player_background()
		_show_line()
	_box.reveal_current_line()


func _restore_player_background() -> void:
	if _session.is_player_line():
		var background := _session.previous_non_player_line(_world)
		if not background.is_empty():
			_box.restore_previous_line(
				_with_player_name(background["speaker"]), background["portrait"], _with_player_name(background["text"])
			)


func _with_player_name(authored_text: String) -> String:
	var player_name := GameSession.player_name()
	if player_name == GameSession.DEFAULT_PLAYER_NAME:
		return authored_text
	if _locale.begins_with("en"):
		return authored_text.replace("The protagonist", player_name).replace("the protagonist", player_name)
	return authored_text.replace(GameSession.DEFAULT_PLAYER_NAME, player_name)


func _finish_dialogue() -> void:
	var finished := _on_finished
	close()
	if finished.is_valid():
		finished.call()


func _choose(index: int) -> void:
	if _finish_on_choice:
		var chosen := _on_choice
		close()
		if chosen.is_valid():
			chosen.call(index)
		return
	if _on_choice.is_valid():
		_on_choice.call(index)
	_session.choose(index)
	_show_line()


func _handle_modal_input(event: InputEvent) -> bool:
	if SceneRouter.is_changing_scene():
		return true
	if event.is_action_pressed(&"ui_cancel"):
		return _box.dismiss_overlay()
	if event is InputEventKey and _box.handle_choice_shortcut(event):
		return true
	if event.is_action(&"gameplay_operate"):
		if event.is_action_pressed(&"gameplay_operate") and not event.is_echo():
			_box.request_advance()
		return true
	if event.is_action_pressed(&"ui_accept"):
		var focus := _box.get_viewport().gui_get_focus_owner()
		if focus is BaseButton and _box.is_ancestor_of(focus) and not focus.disabled:
			return false
		return _box.request_advance()
	if not event.is_action(&"shift_world"):
		return false

	if _allow_shift and event.is_action_pressed(&"shift_world"):
		if _instant_shift:
			if not _box.dismiss_overlay():
				_shift_during_dialogue()
		else:
			_box.show_shift_prompt()
	return true


func _shift_during_dialogue() -> void:
	if not _allow_shift or SceneRouter.is_changing_scene():
		return
	if _on_shift.is_valid():
		var shift_action := _on_shift
		close()
		shift_action.call()
		return
	var box := _box
	await SceneRouter.shift_facility(_facility_id, _world)
	# A scene change can outlive the dialogue that requested it.
	if is_open() and _box == box:
		if _shift_ends_dialogue and SceneRouter.current_world != _world:
			close()
			return
		_box.dismiss_shift_prompt()
		_refresh_world(SceneRouter.current_world)


func _refresh_world(world: int) -> void:
	if _world == world:
		return
	_world = world
	if _session.parallel_world_text:
		var next := DialogueData.load_session(_dialogue_id, world, _facts, _locale)
		if next != null:
			next.resume_at(_session)
			_session = next
			_show_line(true)
			return
	if not _session.is_player_line():
		_box.set_portrait(_session.portrait_for(world))
