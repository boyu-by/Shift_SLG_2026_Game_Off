extends RefCounted

const ConfirmationPanel := preload("res://views/ui/confirmation_panel.gd")
const CONFIRMATION_PATH := "res://views/ui/confirmation_panel.tscn"
const CLOCK_CUTAWAY := preload("res://views/facilities/mirror/clock_cutaway.gd")
const CompassApproach := preload("res://views/story/compass_approach.gd")
const TrainingRules := preload("res://views/training/training_rules.gd")
const SURFACE := SceneRouter.World.SURFACE
const INNER := SceneRouter.World.INNER
const MIRROR := &"mirror"
const TOWER := &"tower"
const WORKSHOP := &"workshop"
const STREET := &"street"
const FUSION := &"fusion"
const MIRROR_SHARED_START := 4
const MIRROR_SHARED_END := 38
const VISIT_SHARED_START := 1
const VISIT_SHARED_END := 14
const INNER_VISIT_OLD_CURSORS := [14, 20, 24, 25, 26, 27, 28, 31]
const BELL_CUES := {SURFACE: 3, INNER: 10}
const TOWER_PARALLEL_SCENES := ["v2_4_03", "v2_4_04", "v2_4_05"]

const MIRROR_FAULTS := [
	{
		"id": "FP_MIRROR_HINGE_01",
		"fault_name": "转轴卡滞",
		"title": "便携镜框 · 支架转轴",
		"case": "便携镜框",
		"brief": "支架转轴卡滞，折叠结构无法顺畅展开。",
		"inspect": "转轴在折叠时发涩。它由六角紧固件锁在支架一端。",
		"action": "检修",
		"options": [
			{"id": "part", "label": "替换零件", "choices": ["支架转轴", "传动齿轮", "密封垫圈"]},
			{"id": "tool", "label": "工具", "choices": ["扳手", "螺丝刀", "锤子"]},
		],
		"correct": {"part": 0, "tool": 0},
	},
	{
		"id": "FP_MIRROR_LATCH_01",
		"fault_name": "固定扣松动",
		"title": "便携镜框 · 固定扣",
		"case": "便携镜框",
		"brief": "固定扣松动，镜框轻微晃动后无法锁定。",
		"inspect": "扣件合拢后仍有间隙，槽口用一字螺钉固定。",
		"action": "检修",
		"options": [
			{"id": "part", "label": "替换零件", "choices": ["固定卡扣", "轴承", "传动链条"]},
			{"id": "tool", "label": "工具", "choices": ["螺丝刀", "扳手", "钳子"]},
		],
		"correct": {"part": 0, "tool": 0},
	},
]
const MIRROR_RITUAL := {
	"title": "镜框术式维护",
	"case": "便携镜框",
	"brief": "施展加固术式，让镜框移动时仍能维持两侧的镜像连接。",
	"action": "启动法阵",
	"spell_key": TrainingRules.REINFORCEMENT_SPELL,
}


static func prompt(story: Dictionary, facility: StringName, world: int) -> String:
	var stage: String = story["stage"]
	if story["chapter"] == 3:
		match stage:
			"tea":
				if facility == SceneRouter.RESTAURANT:
					return "与机械姬喝茶" if world == SURFACE else "与炼金人偶喝茶"
			"work":
				if facility == WORKSHOP:
					return "镜框检修" if world == SURFACE else "镜框术式维护"
		return ""
	if chapter_four_location(stage) != facility:
		return ""
	match stage:
		"plaza":
			return "钟楼广场上的两人"
		"interior":
			return "登上钟楼"
		"couple":
			return "便携镜里的声音"
		"core":
			return "查看钟楼核心"
		"confirm", "sacrifice":
			return "将罗盘放入核心"
	return ""


static func open_interaction(story: Dictionary, facility: StringName) -> bool:
	var world := SceneRouter.current_world
	var stage: String = story["stage"]
	if story["chapter"] == 3:
		match stage:
			"tea":
				if facility == SceneRouter.RESTAURANT:
					return _show(story, "v2_3_tea", facility, func() -> void:
						story["tea_world"] = _world_key(world)
						_advance(story, "mirror", &"ST3-001")
					)
			"mirror":
				if facility == MIRROR:
					return _show(story, "v2_3_mirror", facility, _advance.bind(story, "work", &"ST3-002"))
			"work":
				if facility == WORKSHOP:
					return _open_mirror_work(story, world)
			"portable":
				if facility == MIRROR:
					return _show(story, "v2_3_portable", facility, _advance.bind(story, "rest_portable", &""))
			"visit":
				if facility == MIRROR:
					return _show(story, "v2_3_visit", facility, _finish_visit.bind(story))
		return false
	if chapter_four_location(stage) != facility:
		return false
	match stage:
		"plaza":
			var known: Dictionary = story["met_escort"]
			var unmet := "_unmet" if not known.get(_world_key(world), false) else ""
			return _show(story, "v2_4_02", facility, _change_tower_view.bind(story, "interior"), true, unmet)
		"interior":
			return _show(story, "v2_4_03", facility, _change_tower_view.bind(story, "couple"))
		"couple":
			return _show(story, "v2_4_04", facility, _change_tower_view.bind(story, "core"))
		"core":
			return _show(story, "v2_4_05", facility, _advance.bind(story, "confirm", &""))
		"confirm":
			_confirm_compass(story)
			return true
		"sacrifice":
			play_sacrifice(story)
			return true
	return false


static func chapter_four_location(stage: String) -> StringName:
	return TOWER if stage in ["plaza", "interior", "couple", "core", "confirm", "sacrifice"] else &""


static func open_morning(story: Dictionary) -> void:
	if story["stage"] not in ["tea", "visit"]:
		return
	var world := SceneRouter.current_world
	var visiting: bool = story["stage"] == "visit"
	var seen_key := "visit_prompted" if visiting else "tea_prompted"
	if story.get(seen_key, false):
		return
	var id := "v2_3_morning_visit" if visiting else "v2_3_morning_tea"
	var key := StringName(id + "_" + _world_key(world))
	var mark_seen := func() -> void: story[seen_key] = true
	DialogueSystem.start(key, STREET, world, {}, mark_seen, false, {
		"allow_shift": false,
		"on_cancel": mark_seen,
	})


static func open_bell(story: Dictionary) -> void:
	_show(story, "v2_3_bell", STREET, _finish_bell.bind(story))


static func open_street(story: Dictionary) -> void:
	_show(story, "v2_4_01", STREET, _advance.bind(story, "plaza", &""))


static func _open_mirror_work(story: Dictionary, world: int, selected_fault := "", reuse_panel := false) -> bool:
	var local: Dictionary = story["local"][_world_key(world)]
	if not local.get("mirror_intro", false):
		return _show(story, "v2_3_work", WORKSHOP, func() -> void:
			local["mirror_intro"] = true
			_open_mirror_work(story, world)
		)
	if world == INNER:
		var config := MIRROR_RITUAL.duplicate(true)
		config["draft"] = local.get("mirror_ritual", {})
		config["on_draft"] = func(draft: Dictionary) -> void: local["mirror_ritual"] = draft
		return GameSession.open_story_exercise(&"ritual", config, func(_draft: Dictionary) -> void:
			_mirror_repaired(story)
		)

	var repairs: Dictionary = local.get("mirror_faults", {})
	local["mirror_faults"] = repairs
	for fault: Dictionary in MIRROR_FAULTS:
		var id: String = fault["id"]
		if repairs.get(id, false) or (not selected_fault.is_empty() and selected_fault != id):
			continue
		var config := fault.duplicate(true)
		var fault_cards: Array[Dictionary] = []
		for item: Dictionary in MIRROR_FAULTS:
			var item_id: String = item["id"]
			fault_cards.append({
				"title": item["fault_name"], "current": item_id == id, "solved": repairs.get(item_id, false),
				"activate": _switch_mirror_fault.bind(story, world, item_id),
			})
		config["fault_cards"] = fault_cards
		config["draft"] = local.get(id, {})
		config["on_draft"] = func(draft: Dictionary) -> void: local[id] = draft
		config["keep_open_on_solve"] = repairs.size() + 1 < MIRROR_FAULTS.size()
		var finish_fault := func(_draft: Dictionary) -> void:
			local.erase(id)
			repairs[id] = true
			if repairs.size() == MIRROR_FAULTS.size():
				_mirror_repaired(story)
			else:
				_open_mirror_work(story, world, "", true)
		return GameSession.open_story_exercise(&"repair", config, finish_fault, reuse_panel or not selected_fault.is_empty())
	return false


static func _switch_mirror_fault(story: Dictionary, world: int, id: String) -> bool:
	return _open_mirror_work(story, world, id)


static func _mirror_repaired(story: Dictionary) -> void:
	story["mirror_frame_portable"] = true
	_advance(story, "portable", &"M3-001")
	var world := SceneRouter.current_world
	var dialogue := StringName("v2_3_revisit_" + _world_key(world))
	DialogueSystem.start(dialogue, WORKSHOP, world, {}, Callable(), false)


static func _finish_visit(story: Dictionary) -> void:
	_advance(story, "bell", &"ST3-003")
	await SceneRouter.return_to_map(SceneRouter.current_world)


static func _finish_bell(story: Dictionary) -> void:
	var worlds: Dictionary = story["local"]
	var local: Dictionary = worlds[_world_key(SceneRouter.current_world)]
	if not local.get("bell_cutaway_played", false):
		await _play_bell_cutaway(local)
	while local.get("bell_cutaway_active", false):
		await GameSession.get_tree().process_frame
	for world_key in worlds:
		worlds[world_key].erase("bell_cutaway_played")
	_advance(story, "rest", &"EV3-001")


static func _play_bell_cutaway(local: Dictionary) -> void:
	local["bell_cutaway_played"] = true
	local["bell_cutaway_active"] = true
	var cutaway: Control = CLOCK_CUTAWAY.new()
	UIManager.mount_modal(cutaway, func(_event: InputEvent) -> bool: return true)
	await cutaway.play(false)
	UIManager.unmount_modal(cutaway)
	cutaway.queue_free()
	local.erase("bell_cutaway_active")


static func _confirm_compass(story: Dictionary) -> void:
	var overlay := (load(CONFIRMATION_PATH) as PackedScene).instantiate() as ConfirmationPanel
	var close := func() -> void:
		UIManager.unmount_modal(overlay)
		overlay.queue_free()
	overlay.cancelled.connect(close)
	overlay.confirmed.connect(func() -> void:
		close.call()
		_advance(story, "sacrifice", &"")
		play_sacrifice(story)
	)
	UIManager.mount_modal(overlay, func(event: InputEvent) -> bool:
		if event.is_action_pressed(&"ui_cancel"):
			close.call()
			return true
		if event.is_action_pressed(&"shift_world"):
			close.call()
			_shift_compass_confirmation(story)
			return true
		return event.is_action(&"shift_world")
	)
	overlay.present(SceneRouter.current_world == INNER, "献祭罗盘？",
		"融合后，这枚罗盘将永久失去翻转能力。", "放入罗盘", "稍后再说")


static func _shift_compass_confirmation(story: Dictionary) -> void:
	await SceneRouter.shift_facility(TOWER, SceneRouter.current_world)
	if SceneRouter.is_at_location(TOWER, SceneRouter.current_world):
		_confirm_compass(story)


static func play_sacrifice(story: Dictionary) -> void:
	if not SceneRouter.is_at_location(TOWER, SceneRouter.current_world) or UIManager.has_modal():
		return
	var scene := GameSession.get_tree().current_scene
	if scene.has_method(&"play_compass_approach"):
		await scene.call(&"play_compass_approach")
	if is_instance_valid(scene) and GameSession.get_tree().current_scene == scene:
		_show(story, "v2_4_06", TOWER, _fuse.bind(story), false)


static func _fuse(story: Dictionary) -> void:
	GameAudio.play(&"metal")
	story["convergence"] = 100
	story["world_fusion_complete"] = true
	story["compass"] = "ordinary"
	story["stage"] = "fusion_07"
	GameSession.state_changed.emit()
	GameSession.story_checkpoint()
	await SceneRouter.open_story_view()
	resume_fusion(story)


static func resume_fusion(story: Dictionary) -> void:
	var stage: String = story["stage"]
	if stage not in ["fusion_07", "fusion_08", "fusion_09"]:
		return
	var scene := GameSession.get_tree().current_scene
	if scene != null and scene.has_method(&"present_fusion_scene"):
		await scene.call(&"present_fusion_scene", int(stage.right(2)))
		if not is_instance_valid(scene) or GameSession.get_tree().current_scene != scene:
			return
		if stage in ["fusion_07", "fusion_09"]:
			scene.call(&"ring_bell")
	var next: String = {"fusion_07": "fusion_08", "fusion_08": "fusion_09", "fusion_09": "complete"}[stage]
	_show(story, "v2_4_" + stage.right(2), FUSION, func() -> void:
		if next == "complete":
			story["stage"] = next
			GameSession.complete_game()
		else:
			_advance(story, next, &"")
			resume_fusion(story)
	, false)


static func _change_tower_view(story: Dictionary, stage: String) -> void:
	await SceneRouter.present_story_transition(_advance.bind(story, stage, &""))


static func _advance(story: Dictionary, stage: String, id: StringName) -> void:
	story["stage"] = stage
	if id != &"":
		GameSession.record_story_node(id)
	else:
		GameSession.state_changed.emit()
	GameSession.story_checkpoint()


static func _show(story: Dictionary, name: String, facility: StringName, done: Callable, allow_shift := true, suffix := "") -> bool:
	var world := SceneRouter.current_world
	var key := _world_key(world)
	var local: Dictionary = story["local"][key]
	_migrate_dialogue_cursors(local, world)
	var cursor_key := name + suffix
	var first_line := VISIT_SHARED_START if name == "v2_3_visit" and story.get("visit_prompted", false) else 0
	var on_shift := Callable()
	if allow_shift:
		on_shift = func() -> void:
			if facility == STREET:
				await SceneRouter.shift_map_world()
			else:
				await SceneRouter.shift_facility(facility, world)
			var target := SceneRouter.current_world
			if target == world:
				_show(story, name, facility, done, allow_shift, suffix)
			elif facility == STREET:
				if name == "v2_3_bell":
					open_bell(story)
				else:
					open_street(story)
			else:
				var line := int(local.get(cursor_key, 0))
				var target_local: Dictionary = story["local"][_world_key(target)]
				_migrate_dialogue_cursors(target_local, target)
				if name in TOWER_PARALLEL_SCENES:
					target_local[cursor_key] = line
				elif name == "v2_3_mirror" and line >= MIRROR_SHARED_START:
					target_local[cursor_key] = maxi(int(target_local.get(cursor_key, 0)), mini(line, MIRROR_SHARED_END))
				elif name == "v2_3_visit" and line >= VISIT_SHARED_START:
					target_local[cursor_key] = maxi(int(target_local.get(cursor_key, 0)), mini(line, VISIT_SHARED_END))
				open_interaction(story, facility)
	var facts := {"had_tea_here": story.get("tea_world", key) == key}
	return DialogueSystem.start(StringName(name + "_" + key + suffix), facility, world, facts, func() -> void:
		local.erase(cursor_key)
		done.call()
	, false, {
		"allow_shift": allow_shift,
		"allow_cancel": facility not in [FUSION, STREET],
		"line": maxi(int(local.get(cursor_key, 0)), first_line),
		"on_line": func(_world: int, index: int) -> void:
			local[cursor_key] = index
			if name == "v2_3_bell" and index == BELL_CUES[world] and not local.get("bell_cutaway_played", false):
				_play_bell_cutaway(local)
			_present_story_line(name, facility, index, world),
		"on_shift": on_shift,
	})


static func _migrate_dialogue_cursors(local: Dictionary, world: int) -> void:
	if world == SURFACE and not local.get("portable_dialogue_revised", false):
		local["portable_dialogue_revised"] = true
		if local.has("v2_3_portable"):
			var former_line := clampi(int(local["v2_3_portable"]), 0, 2)
			local["v2_3_portable"] = [4, 9, 12][former_line]
	if local.get("dialogue_cursors_revised", false):
		return
	local["dialogue_cursors_revised"] = true
	# Older saves used the shorter drafts of the visit, repair discussion and evening bell.
	var visit := int(local.get("v2_3_visit", 0))
	if visit >= 13:
		local["v2_3_visit"] = (
			INNER_VISIT_OLD_CURSORS[mini(visit - 13, INNER_VISIT_OLD_CURSORS.size() - 1)] if world == INNER else visit + 1
		)
	if world == INNER:
		var work := int(local.get("v2_3_work", 0))
		if work >= 7:
			local["v2_3_work"] = work + 2
		var bell := int(local.get("v2_3_bell", 0))
		if bell >= 2:
			local["v2_3_bell"] = BELL_CUES[INNER] if bell == 2 else 18


static func _present_story_line(name: String, facility: StringName, index: int, world: int) -> void:
	var scene := GameSession.get_tree().current_scene
	if scene == null:
		return
	if facility == FUSION and scene.has_method(&"show_fusion_line"):
		scene.call(&"show_fusion_line", index)
	elif name == "v2_4_06":
		CompassApproach.show_sacrifice_line(scene.get_node_or_null("Interface"), index, world == INNER)


static func _world_key(world: int) -> String:
	return "surface" if world == SURFACE else "inner"
