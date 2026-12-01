extends Node

signal state_changed
signal task_notice_changed

const QuestSystem := preload("res://app/quests/quest_system.gd")
const SaveIO := preload("res://app/save_io.gd")
const ChapterTwo := preload("res://app/training/chapter_two.gd")
const ChapterThree := preload("res://app/story/chapter_three.gd")
const EarlyChapters := preload("res://app/story/early_chapters.gd")
const DayWork := preload("res://app/story/day_work.gd")
const LaterChapters := preload("res://app/story/later_chapters.gd")
const Prologue := preload("res://app/story/prologue.gd")
const StoryTasks := preload("res://app/story/story_tasks.gd")
const TrainingRules := preload("res://views/training/training_rules.gd")
const SceneAtmosphere := preload("res://views/effects/scene_atmosphere.gd")
const TRAINING_PANEL_PATH := "res://views/training/training_panel.tscn"
const CONVERGENCE_VEIL_PATH := "res://views/story/convergence_veil.gd"
const SAFE_FLIGHT := &"safe_flight"
const SAVE_VERSION := 1
const DEFAULT_PLAYER_NAME := "主角"
const MAX_PLAYER_NAME_LENGTH := 12
const WORLD_IDS := {
	SceneRouter.World.SURFACE: "surface",
	SceneRouter.World.INNER: "inner",
}
const INITIAL_STATE := {
	"day_id": "day_01",
	"player_name": DEFAULT_PLAYER_NAME,
	"facilities": {"surface": {"workshop": {"regulator_repaired": false}}},
	"environment": {
		"surface": {"airport": {"weather": "windy"}},
		"inner": {"airport": {"weather": "mist"}},
	},
	"quests": {"safe_flight": {"phase": "offered"}},
	"inventory": {"flight_token": 0},
	"gold": 0,
	"chapter1": {"phase": "offered"},
	"story": {
		"chapter": 0,
		"stage": "opening",
		"convergence": 0,
		"completed": {},
		"met_escort": {"surface": false, "inner": false},
		"local": {"surface": {}, "inner": {}},
	},
}
const DAY_END_REQUIREMENTS := {
	1: {"rest": ["T0-001", "ST1-001"]},
	2: {"rest": ["M2-001", "ST2-001", "EV2-001"]},
	3: {
		"rest_portable": ["ST3-001", "ST3-002", "M3-001"],
		"rest": ["ST3-001", "ST3-002", "M3-001", "ST3-003", "EV3-001"],
	},
}

var _quest_system := QuestSystem.new()
var _state := INITIAL_STATE.duplicate(true)
var _resting := false
var _ending_save_error: Error = OK
var _training_panel: Control
var _training_room: Node
var _training_draft: Dictionary
var _training_on_draft: Callable
var _training_on_solved: Callable
var _training_keep_open_on_solve := false
var _task_keys: Dictionary = {}
var _unread_tasks: Dictionary = {}
var _task_notice_revision := 0
var _latest_task_notice: Dictionary = {}


func _ready() -> void:
	_quest_system.load_quest(SAFE_FLIGHT)
	get_tree().scene_changed.connect(_refresh_scene_presentation)
	SceneRouter.world_changed.connect(func(_world: int) -> void:
		_refresh_scene_presentation()
		_refresh_task_notices()
	)
	state_changed.connect(_refresh_scene_presentation)
	state_changed.connect(_refresh_task_notices)


func regulator_repaired() -> bool:
	return _state["facilities"]["surface"]["workshop"]["regulator_repaired"]


func airport_weather() -> String:
	return _state["environment"]["surface"]["airport"]["weather"]


func map_weather(world: int) -> String:
	if world == SceneRouter.World.INNER:
		return _state["environment"]["inner"]["airport"]["weather"]
	return airport_weather()


func flight_token_count() -> int:
	return _state["inventory"]["flight_token"]


func day_number() -> int:
	return maxi(1, String(_state["day_id"]).trim_prefix("day_").to_int())


func gold_count() -> int:
	return _state["gold"]


func player_name() -> String:
	return _state["player_name"]


func normalized_player_name(raw_name: String) -> String:
	var clean_name := raw_name.strip_edges().replace("　", " ").strip_edges()
	if clean_name.is_empty() or clean_name.length() > MAX_PLAYER_NAME_LENGTH:
		return ""
	var has_visible_character := false
	for index in clean_name.length():
		var character := clean_name.unicode_at(index)
		if character < 32 or (character >= 127 and character < 160):
			return ""
		# Keep editable Unicode names, including composed characters, on a single visible line.
		if character in [0x00AD, 0x061C, 0x180E, 0x200B, 0x200E, 0x200F, 0x2028, 0x2029, 0xFEFF]:
			return ""
		if (character >= 0x202A and character <= 0x202E) or (character >= 0x2060 and character <= 0x206F):
			return ""
		if character not in [0x20, 0x00A0, 0x1680, 0x200C, 0x200D, 0x202F, 0x205F] and (character < 0x2000 or character > 0x200A):
			has_visible_character = true
	return clean_name if has_visible_character else ""


func chapter_number() -> int:
	return _state["story"]["chapter"]


func story_stage() -> String:
	return _state["story"]["stage"]


func convergence() -> int:
	return _state["story"]["convergence"]


func is_shift_enabled() -> bool:
	return chapter_number() > 0 and convergence() < 100 and not _is_glimpse_pending()


func is_chapter_complete() -> bool:
	return is_story_node_complete(&"ST1-001")


func is_story_node_complete(id: StringName) -> bool:
	return _state["story"]["completed"].has(String(id))


func sailor_visit_active() -> bool:
	return DayWork.sailor_visit_active(_state)


func talk_to_sailor() -> void:
	if _can_interact() and SceneRouter.is_in_facility(&"restaurant", SceneRouter.World.SURFACE):
		DayWork.talk_to_sailor(_state)


func hunter_visit_active(world: int) -> bool:
	return DayWork.hunter_interaction(_state, world).is_valid()


func iron_sample_active() -> bool:
	return DayWork.iron_sample_active(_state)


func talk_to_hunter() -> void:
	var world := SceneRouter.current_world
	if not _can_interact() or not SceneRouter.is_in_facility(&"restaurant", world):
		return
	var interaction := DayWork.hunter_interaction(_state, world)
	if interaction.is_valid():
		interaction.call()


func open_potion_workbench() -> void:
	var facility := SceneRouter.RESTAURANT
	var world := SceneRouter.World.INNER
	if chapter_number() > 0 and _can_interact() and SceneRouter.is_in_facility(facility, world):
		EarlyChapters.choose_location(facility, world, DayWork.actions_at(_state, facility, world))


func is_game_complete() -> bool:
	return _state["story"]["completed"].has("ST4-001")


func is_mirror_entrance_open() -> bool:
	return (chapter_number() == 2 and story_stage() in [EarlyChapters.MIRROR_OPEN_STAGE, "rest"]) or (
		chapter_number() >= 3 and convergence() < 100
	)


func is_mirror_interaction_available() -> bool:
	return (_is_glimpse_pending() and not _state.get("early", {}).get("glimpse_running", false)) or (
		chapter_number() == 3 and story_stage() in ["mirror", "portable", "visit"]
	)


func _is_glimpse_pending() -> bool:
	return chapter_number() == 2 and story_stage() == EarlyChapters.MIRROR_OPEN_STAGE


func chapter_three_event() -> StringName:
	match chapter_number():
		2:
			return &"ch3_02" if mirror_display_level() else &"ch3_01"
		3:
			return &"ch3_01" if story_stage() == "tea" else &"ch3_02"
	return &""


func mirror_connected() -> bool:
	return _state["story"]["completed"].has("ST3-002")


func mirror_display_level() -> int:
	if chapter_number() == 2:
		return 2 if _state.get("early", {}).get("glimpse_visible", false) or _state["story"].get("early", {}).get("glimpse_visible", false) else 0
	return 2 if mirror_connected() or (chapter_number() >= 3 and story_stage() == "mirror") else 0


func day_end_task() -> StringName:
	if _resting:
		return &""
	var day_requirements: Dictionary = DAY_END_REQUIREMENTS.get(chapter_number(), {})
	var required: Array = day_requirements.get(story_stage(), [])
	if required.is_empty():
		return &""
	for id: String in required:
		if not is_story_node_complete(StringName(id)):
			return &""
	return &"rest"


func task_entries() -> Array[Dictionary]:
	var world := SceneRouter.current_world
	var entries := StoryTasks.entries(_state, world)
	if not is_game_complete() and convergence() < 100:
		entries.append_array(DayWork.task_entries(_state, world))
	return entries


func main_objective() -> Dictionary:
	if _resting or is_game_complete():
		return {}
	var objectives := StoryTasks.entries(_state, SceneRouter.current_world)
	if not objectives.is_empty():
		return objectives[0]
	if day_end_task() != &"":
		return {"id": &"rest", "summary": "今天的主线已完成。可以继续做选做任务，或休息到明天。"}
	return {}


func task_action_label(entry: Dictionary) -> String:
	if entry["id"] == &"rest":
		return tr("休息到明天")
	var destination: StringName = entry["destination"]
	var world: int = entry["destination_world"]
	var place := tr(SceneRouter.location_name(destination, world))
	if world != SceneRouter.current_world and not is_shift_enabled():
		return tr("查看前往条件")
	if destination == &"map" and SceneRouter.is_on_map() and world == SceneRouter.current_world:
		return tr("继续剧情")
	if SceneRouter.is_at_location(destination, world):
		if destination == SceneRouter.STATION:
			return tr("查看%s") % place
		return tr("继续剧情") if entry["required"] else tr("查看现场指引")
	if world != SceneRouter.current_world:
		return tr("翻转并前往%s") % place
	return tr("返回主地图") if destination == &"map" else tr("前往%s") % place


func task_notice() -> Dictionary:
	if _resting or not SceneRouter.is_in_game():
		return {}
	if _latest_task_notice.is_empty() and _unread_tasks.is_empty():
		return {}
	var notice := _latest_task_notice.duplicate()
	notice["count"] = _unread_tasks.size()
	if notice.has("prefix"):
		notice["title"] = "%s · %s" % [tr(notice["prefix"]), tr(notice["task_title"])]
	return notice


func acknowledge_task_notice() -> void:
	if not _unread_tasks.is_empty() or not _latest_task_notice.is_empty():
		_unread_tasks.clear()
		_latest_task_notice.clear()
		task_notice_changed.emit()


func expire_task_notice(key: String) -> void:
	if key == _latest_task_notice.get("key"):
		dismiss_task_popup()


func dismiss_task_popup() -> void:
	if not _latest_task_notice.is_empty():
		_latest_task_notice.clear()
		task_notice_changed.emit()


func _refresh_task_notices(publish := true) -> void:
	var present: Dictionary = {}
	var updates: Dictionary = {}
	var existing: Dictionary = {}
	var before := _latest_task_notice.duplicate()
	for entry: Dictionary in task_entries():
		var key: String = entry["notification_key"]
		var id: StringName = entry["id"]
		var previous: Dictionary = _task_keys.get(id, {})
		present[id] = {"key": key, "title": entry["title"], "status": entry["status"]}
		if entry["required"]:
			present[id]["summary"] = entry["summary"]
			present[id]["world"] = SceneRouter.current_world
		if not publish:
			continue
		var prefix := ""
		if previous.is_empty():
			prefix = "新任务"
		elif key != previous["key"] or entry["status"] != previous["status"] or (
			entry["required"] and SceneRouter.current_world == previous.get("world") and entry["summary"] != previous.get("summary")
		):
			prefix = "任务更新"
		var notice_key := "%s|%s" % [key, entry["status"]]
		var unread_group := updates
		var revision: String = _unread_tasks.get(notice_key, {}).get("key", "")
		if prefix.is_empty():
			prefix = _unread_tasks.get(notice_key, {}).get("prefix", "")
			unread_group = existing
		else:
			_task_notice_revision += 1
			revision = "%s|%d" % [notice_key, _task_notice_revision]
		if not prefix.is_empty():
			unread_group[notice_key] = {
				"key": revision,
				"prefix": prefix,
				"task_id": id,
				"task_title": entry["title"],
				"message": entry["summary"],
			}
	if not publish:
		_latest_task_notice.clear()
	elif not updates.is_empty():
		# A fresh update replaces the popup immediately. Simultaneous updates prefer the required objective.
		_latest_task_notice = updates.values()[0].duplicate()
	else:
		if _latest_task_notice.has("task_id") and not present.has(_latest_task_notice["task_id"]):
			_latest_task_notice.clear()
		for id: StringName in _task_keys:
			if not present.has(id) and (is_story_node_complete(id) or DayWork.is_task_completed(_state, id)):
				_task_notice_revision += 1
				_latest_task_notice = {
					"key": "completed|%d" % _task_notice_revision,
					"title": "任务完成",
					"message": _task_keys[id]["title"],
				}
				break
	_task_keys = present
	updates.merge(existing)
	if _unread_tasks != updates or before != _latest_task_notice:
		_unread_tasks = updates
		task_notice_changed.emit()


func record_story_node(id: StringName) -> void:
	var completed: Dictionary = _state["story"]["completed"]
	if completed.has(String(id)):
		return
	completed[String(id)] = true
	if id == &"ST1-001":
		_state["chapter1"]["phase"] = "succeeded"
		_state["story"]["convergence"] = 10
	state_changed.emit()


func open_task(task_id: StringName) -> void:
	if task_id == &"rest":
		MenuSystem.open_day_end()
		return
	if not SceneRouter.is_in_game() or not _can_interact():
		return
	for entry: Dictionary in task_entries():
		if entry["id"] == task_id:
			await _travel_to_task(entry)
			return


func _travel_to_task(entry: Dictionary) -> void:
	var destination: StringName = entry["destination"]
	var world: int = entry["destination_world"]
	var summary: String = entry["summary"]
	if world != SceneRouter.current_world and not is_shift_enabled():
		_show_task_hint(entry, tr("暂时无法翻转到%s。%s") % [tr(SceneRouter.world_name(world)), tr(summary)])
		return
	if destination == &"mirror" and not is_mirror_entrance_open():
		_show_task_hint(entry, summary)
		return
	if destination == &"fusion":
		_show_task_hint(entry, summary)
		return
	if destination == &"map":
		await SceneRouter.return_to_map(world)
		return
	var already_here := SceneRouter.is_at_location(destination, world)
	if not already_here:
		await SceneRouter.open_facility(destination, world)
	if not _can_interact() or not SceneRouter.is_at_location(destination, world):
		return
	# The station is an interaction on the map and has no separate scene to walk into.
	if destination == SceneRouter.STATION or (already_here and entry["required"]):
		if open_early_facility(destination):
			return
	if already_here or not entry["required"]:
		_show_task_hint(entry, summary)


func _show_task_hint(entry: Dictionary, message: String) -> void:
	get_tree().call_group(&"game_hud", &"show_feedback", message, false, false, entry)


func open_mirror_interaction() -> void:
	open_early_facility(&"mirror")


func on_facility_arrival(facility: StringName) -> void:
	if _is_glimpse_pending() and facility in [&"mirror", SceneRouter.RESTAURANT] and _can_interact():
		EarlyChapters.resume_glimpse(_state, SceneRouter.current_world)


func facility_prompt(facility: StringName) -> String:
	var world := SceneRouter.current_world
	match chapter_number():
		0:
			return Prologue.prompt(story_stage(), facility)
		3, 4:
			var label := LaterChapters.prompt(_state["story"], facility, world)
			if not label.is_empty():
				return label
	if chapter_number() in [1, 2, 3, 4]:
		return EarlyChapters.facility_prompt(_state, facility)
	return ""


func open_early_facility(facility: StringName) -> bool:
	if not SceneRouter.is_at_location(facility, SceneRouter.current_world) or not _can_interact():
		return false
	if facility == &"mirror" and not is_mirror_interaction_available():
		return false
	match chapter_number():
		0:
			return Prologue.open_interaction(_state["story"], facility)
		3, 4:
			if LaterChapters.open_interaction(_state["story"], facility):
				return true
	if chapter_number() in [1, 2, 3, 4]:
		return EarlyChapters.open_facility(_state, facility)
	return false


func _can_interact() -> bool:
	return not (_resting or is_game_complete() or SceneRouter.is_changing_scene() or UIManager.has_modal() or get_tree().paused)


func rest() -> void:
	if day_end_task() == &"" or not _can_interact():
		return
	_resting = true
	var story: Dictionary = _state["story"]
	var chapter := chapter_number()
	var stage := story_stage()
	_state["day_id"] = "day_%02d" % (day_number() + 1)
	if stage == "rest":
		match chapter:
			1:
				story["chapter"] = 2
				story["stage"] = "briefing"
				story["convergence"] = 30
				_state["environment"]["surface"]["airport"]["weather"] = "clear"
			2:
				story["chapter"] = 3
				story["stage"] = "tea"
				story["convergence"] = 60
				_state["environment"]["inner"]["airport"]["weather"] = "clear"
			3:
				story["chapter"] = 4
				story["stage"] = "street"
				story["convergence"] = 90
	elif chapter == 3 and stage == "rest_portable":
		story["stage"] = "visit"
	EarlyChapters.handle_morning(_state)
	var world := SceneRouter.current_world
	await SceneRouter.return_to_map(world)
	state_changed.emit()
	await MenuSystem.show_day_titles([tr("第 %d 天") % day_number()])
	_resting = false
	state_changed.emit()
	story_checkpoint()
	on_map_arrival()


func on_map_arrival() -> void:
	if not _can_interact():
		return
	if chapter_number() == 1 and story_stage() == "escort":
		EarlyChapters.open_escort_guidance(_state, SceneRouter.current_world)
	elif _is_glimpse_pending():
		EarlyChapters.resume_glimpse(_state, SceneRouter.current_world)
	elif chapter_number() == 3:
		if story_stage() == "bell":
			LaterChapters.open_bell(_state["story"])
		elif story_stage() in ["tea", "visit"]:
			LaterChapters.open_morning(_state["story"])
	elif chapter_number() == 4 and story_stage() == "street":
		LaterChapters.open_street(_state["story"])


func _refresh_scene_presentation() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var world: int = SceneRouter.current_world
	var inner := world == SceneRouter.World.INNER
	var site := &"map" if SceneRouter.is_on_map() else &""
	if site == &"":
		for facility: StringName in SceneAtmosphere.PROFILES:
			if SceneRouter.is_in_facility(facility, world):
				site = facility
				break
	if site == &"":
		return
	var outdoor_tower := site == &"tower" and chapter_number() == 4 and story_stage() in ["plaza", "couple"]
	var parent: Node = scene
	var hud: Control
	if site == &"map":
		hud = scene.find_child("GameHUD", true, false) as Control
		if hud == null:
			return
		parent = hud.get_parent()

	var atmosphere := parent.get_node_or_null("SceneAtmosphere") as ColorRect
	if atmosphere == null:
		atmosphere = SceneAtmosphere.new()
		atmosphere.name = "SceneAtmosphere"
		atmosphere.z_index = 7 if site != &"map" else 0
		parent.add_child(atmosphere)
		if hud != null:
			parent.move_child(atmosphere, hud.get_index())
	var evening := chapter_number() == 3 and story_stage() in ["bell", "rest"]
	atmosphere.call(&"update_view", site, inner, evening, map_weather(world), outdoor_tower)

	var veil := parent.get_node_or_null("ConvergenceVeil") as Node2D
	if convergence() != 90 or site not in [&"map", &"tower"]:
		if veil != null:
			veil.queue_free()
		return
	if veil == null:
		var script := load(CONVERGENCE_VEIL_PATH) as Script
		veil = script.new()
		veil.name = "ConvergenceVeil"
		veil.z_index = 6 if site == &"tower" else 0
		parent.add_child(veil)
		if hud != null:
			parent.move_child(veil, hud.get_index())
	veil.call(&"set_location", &"plaza" if outdoor_tower else site, inner)


func story_checkpoint() -> void:
	var error := _write_snapshot()
	if error != OK:
		show_feedback("自动保存失败，可在聚落地图的暂停菜单手动保存。")


func complete_game() -> void:
	record_story_node(&"ST4-001")
	_ending_save_error = _write_snapshot()
	await SceneRouter.open_chapter_ending(SceneRouter.current_world)


func chapter_save_error() -> Error:
	return _ending_save_error


func retry_chapter_save() -> Error:
	if is_game_complete() and SceneRouter.is_on_chapter_ending():
		_ending_save_error = _write_snapshot()
	return _ending_save_error


func show_feedback(message: String, opens_tasks := false) -> void:
	get_tree().call_group(&"game_hud", &"show_feedback", message, opens_tasks)


func open_story_exercise(mode: StringName, config: Dictionary, on_solved: Callable, switch_fault := false) -> bool:
	var has_panel := is_instance_valid(_training_panel)
	if has_panel:
		if not switch_fault or get_tree().current_scene != _training_room or UIManager.has_modal(_training_panel):
			return false
	elif switch_fault or UIManager.has_modal():
		return false
	if mode == &"ritual" and not is_story_node_complete(&"M3-001") and config.get("spell_key", "").is_empty():
		config = config.duplicate()
		var spells := TrainingRules.SPELLS.duplicate()
		spells.erase(TrainingRules.REINFORCEMENT_SPELL)
		config["options"] = [{"id": "spell", "label": "术式", "choices": spells}]
	if not has_panel:
		var scene := load(TRAINING_PANEL_PATH) as PackedScene
		if scene == null:
			return false
		_training_panel = scene.instantiate()
		_training_room = get_tree().current_scene
		_training_room.tree_exiting.connect(close_story_exercise)
		_training_panel.connect(&"draft_changed", _update_training_draft)
		_training_panel.connect(&"exited", close_story_exercise)
		_training_panel.connect(&"solved", _finish_story_exercise)
		UIManager.mount_modal(_training_panel, Callable(_training_panel, &"handle_input"))
	_training_draft = config.get("draft", {}).duplicate(true)
	_training_on_draft = config.get("on_draft", Callable())
	_training_on_solved = on_solved
	_training_keep_open_on_solve = config.get("keep_open_on_solve", false)
	_training_panel.call(&"setup", mode, _training_draft.duplicate(true), config, not has_panel)
	return true


func _update_training_draft(draft: Dictionary) -> void:
	_training_draft.assign(draft)
	if _training_on_draft.is_valid():
		_training_on_draft.call(_training_draft.duplicate(true))


func _finish_story_exercise() -> void:
	var on_solved := _training_on_solved
	var draft := _training_draft.duplicate(true)
	if _training_keep_open_on_solve and on_solved.is_valid():
		on_solved.call(draft)
		# If the next exercise did not take over, dismiss the completed panel.
		if _training_on_solved == on_solved:
			close_story_exercise()
		return
	close_story_exercise()
	if on_solved.is_valid():
		on_solved.call(draft)


func close_story_exercise() -> void:
	if not is_instance_valid(_training_panel):
		return
	if is_instance_valid(_training_room):
		_training_room.tree_exiting.disconnect(close_story_exercise)
	_training_room = null
	UIManager.unmount_modal(_training_panel)
	_training_panel.queue_free()
	_training_panel = null
	_training_draft.clear()
	_training_on_draft = Callable()
	_training_on_solved = Callable()
	_training_keep_open_on_solve = false



func submit_action(action_id: StringName) -> bool:
	if SceneRouter.is_changing_scene():
		return false

	match action_id:
		&"repair_regulator":
			if not SceneRouter.is_in_facility(&"workshop", SceneRouter.World.SURFACE) or regulator_repaired():
				return false
			_state["facilities"]["surface"]["workshop"]["regulator_repaired"] = true
		&"clear_airport_weather", &"release_airport_weather":
			if UIManager.has_modal() or not SceneRouter.is_in_facility(&"workshop", SceneRouter.World.INNER):
				return false
			var weather := "clear" if action_id == &"clear_airport_weather" else "windy"
			if airport_weather() == weather:
				return false
			_state["environment"]["surface"]["airport"]["weather"] = weather
		_:
			return false

	state_changed.emit()
	return true


func quest_view(quest_id: StringName) -> Dictionary:
	return _quest_system.get_view(quest_id, _state, TranslationServer.get_locale())


func accept_quest(quest_id: StringName, issuer: StringName) -> Dictionary:
	if SceneRouter.is_changing_scene():
		return {"ok": false, "reason": &"busy"}

	var world: String = WORLD_IDS[SceneRouter.current_world]
	var result := _quest_system.evaluate_accept(quest_id, _state, world, issuer)
	if result["ok"]:
		_state["quests"][String(quest_id)] = {"phase": "accepted"}
		state_changed.emit()
	return result


func turn_in_quest(quest_id: StringName, issuer: StringName) -> Dictionary:
	if SceneRouter.is_changing_scene():
		return {"ok": false, "reason": &"busy"}

	var world: String = WORLD_IDS[SceneRouter.current_world]
	var result := _quest_system.evaluate_turn_in(quest_id, _state, world, issuer)
	if result["ok"]:
		_state["quests"][String(quest_id)] = {
			"phase": "succeeded",
			"settled_route": result["route_id"],
		}
		_state["inventory"]["flight_token"] += result["reward_tokens"]
		state_changed.emit()
	return result



func has_save() -> bool:
	return SaveIO.load_snapshot(_valid_snapshot)["ok"]


func is_current_progress_saved() -> bool:
	var result := SaveIO.load_snapshot(_valid_snapshot)
	if not result["ok"]:
		return false
	var snapshot: Dictionary = result["snapshot"]
	return _snapshot_world(snapshot) == SceneRouter.current_world and _state_from_snapshot(snapshot) == _state


func start_new_game(name_input := DEFAULT_PLAYER_NAME) -> void:
	if not SceneRouter.is_on_home() or SceneRouter.is_changing_scene() or UIManager.has_modal():
		return
	var resolved_name := normalized_player_name(name_input)
	if resolved_name.is_empty():
		return
	SceneRouter.map_view = SceneRouter.DEFAULT_MAP_VIEW
	_state = INITIAL_STATE.duplicate(true)
	_state["player_name"] = resolved_name
	_task_keys.clear()
	acknowledge_task_notice()
	_ending_save_error = OK
	await SceneRouter.open_facility(&"workshop", SceneRouter.World.SURFACE)
	get_tree().call_group(&"game_hud", &"reset_for_new_run")
	state_changed.emit()
	Prologue.open_interaction(_state["story"], &"workshop")


func save_game(pause_menu: Control = null) -> Error:
	if not _can_access_save(pause_menu):
		return ERR_BUSY
	return _write_snapshot()


func _write_snapshot() -> Error:
	var snapshot := _state.duplicate(true)
	snapshot["schema_version"] = SAVE_VERSION
	snapshot["current_world"] = WORLD_IDS[SceneRouter.current_world]
	return SaveIO.save_snapshot(snapshot, _valid_snapshot)


func load_game(pause_menu: Control = null) -> Dictionary:
	var on_home: bool = SceneRouter.is_on_home() and not SceneRouter.is_changing_scene() and not UIManager.has_modal()
	if not on_home and not _can_access_save(pause_menu):
		return {"ok": false, "reason": &"busy"}

	var result := SaveIO.load_snapshot(_valid_snapshot)
	if not result["ok"]:
		return result

	var snapshot: Dictionary = result["snapshot"]
	_state = _state_from_snapshot(snapshot)
	_refresh_task_notices(false)
	_ending_save_error = OK
	var restored := "" if on_home else ("已读取备份存档。" if result["used_backup"] else "已恢复存档进度。")
	_resume_snapshot.call_deferred(_snapshot_world(snapshot), restored)
	state_changed.emit()
	return {"ok": true, "used_backup": result["used_backup"], "game_complete": is_game_complete()}


func _resume_snapshot(world: int, restored := "") -> void:
	if is_game_complete():
		await SceneRouter.open_chapter_ending(world)
		return
	if chapter_number() == 0:
		var place := Prologue.location_for(story_stage())
		await SceneRouter.open_facility(place, world)
		Prologue.open_interaction(_state["story"], place)
	elif chapter_number() == 4 and convergence() == 100:
		await SceneRouter.open_story_view(world)
		LaterChapters.resume_fusion(_state["story"])
	elif chapter_number() == 4 and story_stage() == "sacrifice":
		await SceneRouter.open_facility(SceneRouter.TOWER, world)
		await LaterChapters.play_sacrifice(_state["story"])
	else:
		await SceneRouter.return_to_map(world)
		if _can_interact() and not restored.is_empty():
			show_feedback(restored)


func _snapshot_world(snapshot: Dictionary) -> int:
	return WORLD_IDS.find_key(snapshot["current_world"])


func _state_from_snapshot(snapshot: Dictionary) -> Dictionary:
	var state := snapshot.duplicate(true)
	state.erase("schema_version")
	state.erase("current_world")
	var saved_name: Variant = state.get("player_name", DEFAULT_PLAYER_NAME)
	var resolved_name := normalized_player_name(saved_name) if saved_name is String else ""
	state["player_name"] = DEFAULT_PLAYER_NAME if resolved_name.is_empty() else resolved_name
	state["inventory"]["flight_token"] = int(state["inventory"]["flight_token"])
	state["gold"] = int(state.get("gold", 0))
	if not state.has("chapter1"):
		state["chapter1"] = {"phase": "offered"}
	if not state.has("story"):
		_migrate_legacy_story(state)
	if not state["environment"].has("inner"):
		var saved_day := String(state["day_id"]).trim_prefix("day_").to_int()
		state["environment"]["inner"] = {"airport": {"weather": "clear" if saved_day >= 3 else "mist"}}
	var story: Dictionary = state["story"]
	story["chapter"] = int(story["chapter"])
	story["convergence"] = int(story["convergence"])
	if state.get("early") is Dictionary:
		state["early"].erase("glimpse_running")
		state["early"].erase("glimpse_visible")
	return state


func _migrate_legacy_story(state: Dictionary) -> void:
	var story: Dictionary = INITIAL_STATE["story"].duplicate(true)
	story["chapter"] = 1
	story["stage"] = "escort"
	story["compass"] = "active"
	story["completed"]["T0-001"] = true
	if state["chapter1"]["phase"] == "succeeded":
		story["chapter"] = 2
		story["stage"] = "briefing"
		story["convergence"] = 30
		story["completed"]["ST1-001"] = true
		state["day_id"] = "day_%02d" % maxi(2, String(state["day_id"]).trim_prefix("day_").to_int())
		state["environment"]["surface"]["airport"]["weather"] = "clear"
	if state.get("chapter2", {}).get("stage") == "complete":
		story["chapter"] = 3
		story["stage"] = "tea"
		story["convergence"] = 60
		for id: String in ["ST2-001", "M2-001", "EV2-001"]:
			story["completed"][id] = true
		state["day_id"] = "day_%02d" % maxi(3, String(state["day_id"]).trim_prefix("day_").to_int())
	if state.get("chapter3", {}).get("event") == String(ChapterThree.COMPLETE):
		story["chapter"] = 4
		story["stage"] = "street"
		story["convergence"] = 90
		for id: String in ["ST3-001", "ST3-002", "M3-001", "ST3-003", "EV3-001"]:
			story["completed"][id] = true
		state["day_id"] = "day_%02d" % maxi(5, String(state["day_id"]).trim_prefix("day_").to_int())
	state.erase("chapter2")
	state.erase("chapter3")
	state["story"] = story


func _can_access_save(pause_menu: Control) -> bool:
	return SceneRouter.is_on_map() and not SceneRouter.is_changing_scene() and not UIManager.has_modal(pause_menu)


func _valid_story(story: Variant) -> bool:
	if not story is Dictionary:
		return false
	var chapter: Variant = story.get("chapter")
	var level: Variant = story.get("convergence")
	if not (chapter is int or chapter is float) or not (level is int or level is float):
		return false
	if chapter != floor(chapter) or level != floor(level):
		return false
	if int(chapter) not in [0, 1, 2, 3, 4] or int(level) not in [0, 10, 30, 60, 90, 100]:
		return false
	if not story.get("stage") is String or not story.get("completed") is Dictionary or not story.get("met_escort") is Dictionary:
		return false
	var local: Variant = story.get("local")
	return local is Dictionary and local.get("surface") is Dictionary and local.get("inner") is Dictionary


func _valid_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.get("schema_version") != SAVE_VERSION or snapshot.get("current_world") not in WORLD_IDS.values():
		return false
	var day: Variant = snapshot.get("day_id")
	if not day is String or day.is_empty():
		return false
	var chapter: Variant = snapshot.get("chapter1", {"phase": "offered"})
	if not chapter is Dictionary or chapter.get("phase") not in ["offered", "active", "succeeded"]:
		return false
	if snapshot.has("story") and not _valid_story(snapshot["story"]):
		return false
	if snapshot.has("chapter2") and (chapter["phase"] != "succeeded" or not ChapterTwo.is_valid(snapshot["chapter2"])):
		return false
	if snapshot.has("chapter3") and (snapshot.get("chapter2", {}).get("stage") != "complete" or not ChapterThree.is_valid(snapshot["chapter3"])):
		return false
	var gold: Variant = snapshot.get("gold", 0)
	if not (gold is int or gold is float) or gold < 0 or gold > 2147483647 or gold != floor(gold):
		return false
	var repaired: Variant = QuestSystem.fact_value(snapshot, "facilities.surface.workshop.regulator_repaired")
	var weather: Variant = QuestSystem.fact_value(snapshot, "environment.surface.airport.weather")
	if not repaired is bool or weather not in ["windy", "clear"]:
		return false
	if snapshot["environment"].has("inner"):
		var inner_weather: Variant = QuestSystem.fact_value(snapshot, "environment.inner.airport.weather")
		if inner_weather not in ["mist", "clear"]:
			return false
	var tokens: Variant = QuestSystem.fact_value(snapshot, "inventory.flight_token")
	if not (tokens is int or tokens is float) or tokens < 0 or tokens > 2147483647 or tokens != floor(tokens):
		return false
	var quest: Variant = QuestSystem.fact_value(snapshot, "quests.safe_flight")
	if not quest is Dictionary or quest.get("phase") not in ["offered", "accepted", "succeeded"]:
		return false
	var day_ended: Variant = snapshot.get("day_ended", false)
	if not day_ended is bool or (day_ended and quest["phase"] != "succeeded"):
		return false
	if quest["phase"] != "succeeded":
		return not quest.has("settled_route")
	var route: Variant = quest.get("settled_route")
	return route is String and _quest_system.has_route(SAFE_FLIGHT, route)
