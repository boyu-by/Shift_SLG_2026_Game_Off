extends RefCounted

const DayWork := preload("res://app/story/day_work.gd")
const HUB := &"hub"
const WORKSHOP := &"workshop"
const MIRROR := &"mirror"
const MIRROR_OPEN_STAGE := "glimpse"
const GLIMPSE_STEPS := [
	[MIRROR, "glimpse"],
	[SceneRouter.RESTAURANT, "after"],
]
const SURFACE_ESCORT_TAIL := &"v2_ch1_surface_escort"
const SURFACE_RECORDS_FIRST_LINE := 41


static func facility_prompt(state: Dictionary, facility: StringName) -> String:
	var world := SceneRouter.current_world
	var story: Dictionary = state["story"]
	var chapter: int = story["chapter"]
	var stage: String = story["stage"]
	var inner := world == SceneRouter.World.INNER
	if facility == HUB:
		if chapter == 2 and stage in ["briefing", "work"] and not _profile(state, world).get("briefed", false):
			return "驿站委托记录" if inner else "站房早间记录"
		if chapter in [1, 2] or not DayWork.actions_at(state, facility, world).is_empty():
			return "和炼金人偶交谈" if inner else "和机械姬交谈"
	if facility == SceneRouter.RESTAURANT:
		if chapter == 1 and stage == "escort":
			return "与等候飞空艇的客人交谈" if inner else "与等候飞空艇的客人交谈"
		if chapter == 2 and stage == "followup":
			return "和炼金人偶交谈" if inner else "和机械姬交谈"
		return "炼药台" if inner else "餐馆柜台"
	if facility == WORKSHOP:
		return "法阵台" if inner else "检修台"
	return ""


static func open_facility(state: Dictionary, facility: StringName) -> bool:
	var world := SceneRouter.current_world
	if not SceneRouter.is_at_location(facility, world) or SceneRouter.is_changing_scene() or UIManager.has_modal():
		return false

	var story: Dictionary = state["story"]
	var chapter: int = story["chapter"]
	var stage: String = story["stage"]
	var actions: Array[Dictionary] = []
	if chapter == 1 and stage == "escort" and facility == SceneRouter.RESTAURANT:
		return _open_escort(state, world)
	if chapter == 2:
		var local := _profile(state, world)
		if stage in ["briefing", "work"] and facility == HUB and not local.get("briefed", false):
			actions.append(action("查看早间记录", _briefing.bind(state, world)))
		elif stage == "work" and facility == WORKSHOP and (local.get("briefed", false) or local.get("work_intro", false)):
			actions.append(action("检查设备" if world == SceneRouter.World.SURFACE else "检查法阵", _work.bind(state, world)))
		elif stage == "followup" and facility == SceneRouter.RESTAURANT:
			var assistant := "和炼金人偶交谈" if world == SceneRouter.World.INNER else "和机械姬交谈"
			actions.append(action(assistant, _followup.bind(state, world)))
		elif stage == MIRROR_OPEN_STAGE and facility in [MIRROR, SceneRouter.RESTAURANT]:
			return resume_glimpse(state, world)
	actions.append_array(DayWork.actions_at(state, facility, world))

	if facility == HUB and chapter in [1, 2] and GameSession.day_end_task() == &"rest":
		actions.append(action("结束今天的工作", _offer_rest.bind(state, world)))
	return choose_location(facility, world, actions)


static func world_key(world: int) -> String:
	return "surface" if world == SceneRouter.World.SURFACE else "inner"


static func handle_morning(state: Dictionary) -> void:
	DayWork.handle_morning(state)


static func action(title: String, started: Callable) -> Dictionary:
	return {"title": title, "started": started}


static func choose_location(facility: StringName, world: int, actions: Array[Dictionary]) -> bool:
	if actions.is_empty():
		return false
	if actions.size() == 1:
		actions[0]["started"].call()
		return true

	var inner := world == SceneRouter.World.INNER
	var speaker := "炼金人偶" if inner else "值班人员"
	var title := "前辈，有什么需要我做的吗？"
	if facility == WORKSHOP:
		speaker = "工坊值班员" if inner else "工作台"
		title = "今天要处理哪一份工作？"
	elif facility == SceneRouter.RESTAURANT:
		speaker = "炼药师" if inner else "值班人员"
		title = "您想先做什么？"
	var choices: Array[Dictionary] = []
	for item: Dictionary in actions:
		choices.append({"zh_CN": item["title"], "next": "close"})
	choices.append({"zh_CN": "稍后再说", "next": "close", "refusal": true})
	var data := {
		"id": "facility_conversation",
		"speaker_name": {"zh_CN": speaker},
		"entry": "options",
		"blocks": {
			"options": {"lines": [{"zh_CN": title}], "choices": choices},
			"close": {"lines": [{"zh_CN": "好。"}]},
		},
	}
	return DialogueSystem.start_definition(data, facility, world, Callable(), {
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index < actions.size():
				actions[index]["started"].call(),
	})


static func _early(state: Dictionary) -> Dictionary:
	if not state.has("early"):
		state["early"] = {}
	return state["early"]


static func _profile(state: Dictionary, world: int) -> Dictionary:
	var early := _early(state)
	var key := world_key(world)
	if not early.has(key):
		early[key] = {}
	return early[key]


static func open_escort_guidance(
	state: Dictionary, world: int, facility := HUB, finished := Callable(),
) -> bool:
	var local := _profile(state, world)
	if local.get("escort_guidance_shown", false):
		return false
	var lines: Dictionary = local.get("lines", {})
	var intro_id := String(_escort_intro_id(world))
	if lines.has(intro_id) or local.get("escort_step", "intro") != "intro":
		# Older saves include the guidance as line zero of the facility dialogue.
		if lines.has(intro_id):
			lines[intro_id] = maxi(0, int(lines[intro_id]) - 1)
		local["escort_guidance_shown"] = true
		return false
	var started := DialogueSystem.start(&"v2_ch1_guidance", facility, world, {}, finished, false, {
		"allow_shift": false,
	})
	if started:
		local["escort_guidance_shown"] = true
	return started


static func _escort_intro_id(world: int) -> StringName:
	return &"v2_ch1_surface_intro" if world == SceneRouter.World.SURFACE else &"v2_ch1_inner_escort"


static func _open_escort(state: Dictionary, world: int) -> bool:
	var facility := SceneRouter.RESTAURANT
	if open_escort_guidance(state, world, facility, _open_escort.bind(state, world)):
		return true
	if world == SceneRouter.World.INNER:
		return _read(state, _escort_intro_id(world), facility, world, _finish_escort.bind(state, world))
	var local := _profile(state, world)
	match String(local.get("escort_step", "intro")):
		"intro":
			return _read(state, _escort_intro_id(world), facility, world, _offer_lunch.bind(state))
		"offer":
			_offer_lunch(state)
		"served":
			_open_lunch_feedback(state)
		"escort":
			_open_escort_tail(state)
		_:
			return false
	return true


static func _mark_acquaintance(state: Dictionary, world: int) -> void:
	var story: Dictionary = state["story"]
	var key := world_key(world)
	story["met_escort"][key] = true
	if not story.has("met_researcher"):
		story["met_researcher"] = {"surface": false, "inner": false}
	story["met_researcher"][key] = true
	_profile(state, world)["met_researcher"] = true
	_profile(state, world)["met_officer"] = true


static func _offer_lunch(state: Dictionary) -> void:
	var world := SceneRouter.World.SURFACE
	_mark_acquaintance(state, world)
	var local := _profile(state, world)
	var first_offer: bool = local.get("escort_step") != "offer"
	local["escort_step"] = "offer"
	if not local.has("police_lunch_status"):
		local["police_lunch_status"] = "ACTIVE" if local.has("lunch_draft") else "OFFERED"
	var started := DialogueSystem.start(&"v2_ch1_surface_lunch", SceneRouter.RESTAURANT, world, {}, Callable(), true, {
		"allow_shift": false,
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index == 0:
				_lunch(state)
			else:
				_open_escort_tail(state),
	})
	if started and first_offer:
		GameSession.state_changed.emit()


static func _lunch(state: Dictionary) -> void:
	var local := _profile(state, SceneRouter.World.SURFACE)
	if state["story"]["chapter"] != 1 or state["story"]["stage"] != "escort" or local.get("escort_step") != "offer":
		return
	var config := {
		"title": "警察的午餐",
		"case": "警察的点餐",
		"brief": "请给我来点顶饿的东西再配一杯啤酒谢谢",
		"guide": "选一份主菜和一种佐料。啤酒随餐供应。",
		"accept_any": true,
		"draft": local.get("lunch_draft", {}),
		"on_draft": func(draft: Dictionary) -> void: local["lunch_draft"] = draft,
	}
	var opened := GameSession.open_story_exercise(&"meal", config, func(draft: Dictionary) -> void:
		local["police_meal"] = draft
		local["police_meal_npc"] = "NPC_POLICE_01"
		local["police_meal_served"] = true
		local.erase("lunch_draft")
		local["police_lunch_status"] = "COMPLETED"
		local["escort_step"] = "served"
		GameSession.record_story_node(&"O1-001")
		_open_lunch_feedback(state),
	)
	if opened and local.get("police_lunch_status") != "ACTIVE":
		local["police_lunch_status"] = "ACTIVE"
		GameSession.state_changed.emit()


static func _open_lunch_feedback(state: Dictionary) -> void:
	var world := SceneRouter.World.SURFACE
	var meal: Dictionary = _profile(state, world).get("police_meal", {})
	var feedback := "谢了。飞空艇到之前，至少能先填填肚子。"
	if meal.get("dish") == 2:
		feedback = "菜凉了点，倒也顶饿。啤酒先放这儿就好。"
	elif meal.get("seasoning") == 1:
		feedback = "嘶，挺辣。正好还有啤酒。谢了。"
	DayWork.say("警察", feedback, SceneRouter.RESTAURANT, world, _open_escort_tail.bind(state), {
		"allow_shift": false, "allow_cancel": false,
	})


static func _open_escort_tail(state: Dictionary) -> void:
	var world := SceneRouter.World.SURFACE
	var local := _profile(state, world)
	if state["story"]["chapter"] != 1 or state["story"]["stage"] != "escort" or local.get("escort_step") not in ["offer", "served", "escort"]:
		return
	var lunch_was_available: bool = local.get("escort_step") == "offer"
	local["escort_step"] = "escort"
	if lunch_was_available:
		GameSession.state_changed.emit()
	if not local.get("escort_records_revision", false):
		# Existing cursors past this point have not seen the newly added records scene.
		var lines: Dictionary = local.get("lines", {})
		var id := String(SURFACE_ESCORT_TAIL)
		if lines.has(id):
			lines[id] = mini(int(lines[id]), SURFACE_RECORDS_FIRST_LINE)
		local["escort_records_revision"] = true
	_read(state, SURFACE_ESCORT_TAIL, SceneRouter.RESTAURANT, world, _finish_escort.bind(state, world))


static func _finish_escort(state: Dictionary, world: int) -> void:
	if state["story"]["chapter"] != 1 or state["story"]["stage"] != "escort":
		return
	_mark_acquaintance(state, world)
	var surface := _profile(state, SceneRouter.World.SURFACE)
	if surface.get("police_lunch_status") != "COMPLETED":
		surface["police_lunch_status"] = "EXPIRED"
	state["story"]["stage"] = "rest"
	GameSession.record_story_node(&"ST1-001")
	GameSession.story_checkpoint()


static func _briefing(state: Dictionary, world: int) -> void:
	_read(state, _chapter_two_line(world, "briefing"), HUB, world, func() -> void:
		_profile(state, world)["briefed"] = true
		state["story"]["stage"] = "work"
		GameSession.state_changed.emit(),
	)


static func _work(state: Dictionary, world: int) -> void:
	if _profile(state, world).get("work_intro", false):
		_open_workbench(state, world)
		return
	_read(state, _chapter_two_line(world, "work"), WORKSHOP, world, func() -> void:
		_profile(state, world)["work_intro"] = true
		_open_workbench(state, world),
	)


static func _open_workbench(state: Dictionary, world: int) -> void:
	var local := _profile(state, world)
	var inner := world == SceneRouter.World.INNER
	var config := {
		"title": "异常术式维护" if inner else "蒸汽设备故障检修",
		"case": "法阵维护委托" if inner else "设备症状",
		"brief": "法阵右侧的魔力流动时断时续，外缘符文间歇失去亮度。" if inner else "右侧蒸汽阀压力读数不稳定，接口处偶尔发出短促嘶响。",
		"draft": local.get("work_draft", {}),
		"correct": {"spell": 0} if inner else {"part": 0, "tool": 0},
		"on_draft": func(draft: Dictionary) -> void: local["work_draft"] = draft,
		"before_attempt": _interrupt_work.bind(state, world),
	}
	if inner:
		config["wrong"] = "魔力接上了一瞬，外缘还是断流。可以换一种术式再试。"
	else:
		config["inspect"] = "阀座震动时，接口有间歇的漏气声。连接处的紧固螺母尚未松动。"
		config["options"] = [
			{"id": "part", "label": "替换零件", "choices": ["密封垫圈", "固定螺栓", "传动齿轮"], "icons": ["repair/part_washer", "repair/part_gear", "repair/part_gear"]},
			{"id": "tool", "label": "维修工具", "choices": ["扳手", "螺丝刀", "锤子"], "icons": ["repair/tool_wrench", "repair/tool_screwdriver", "repair/tool_hammer"]},
		]
		config["wrong_part"] = "传动仍然正常，但阀口的嘶响没有消失。"
		config["wrong_tool"] = "阀座上的螺母没有松开，接口仍然漏气。"
	GameSession.open_story_exercise(&"ritual" if inner else &"repair", config, _finish_work.bind(state, world))


static func _interrupt_work(draft: Dictionary, state: Dictionary, world: int) -> bool:
	var local := _profile(state, world)
	if local.get("work_interrupted", false):
		return false
	local["work_draft"] = draft
	GameSession.close_story_exercise()
	var resume := func() -> void:
		local["work_interrupted"] = true
		local[_work_anomaly_id(world)] = "SEEN"
		_open_workbench(state, world)
	_read(state, _chapter_two_line(world, "interrupt"), WORKSHOP, world, resume, {
		"allow_shift": false, "allow_cancel": false,
		"after_line": _show_workbench_anomaly.bind(world),
	})
	return true


static func _show_workbench_anomaly(line: int, world: int) -> void:
	if line != (0 if world == SceneRouter.World.INNER else 2):
		return
	var room := SceneRouter.get_tree().current_scene
	if room.has_method(&"play_workbench_anomaly"):
		GameAudio.play(&"flip" if world == SceneRouter.World.INNER else &"air")
		room.call(&"play_workbench_anomaly")


static func _finish_work(_draft: Dictionary, state: Dictionary, world: int) -> void:
	if state["story"]["stage"] != "work":
		return
	var local := _profile(state, world)
	local.erase("work_draft")
	local[_work_anomaly_id(world)] = "SEEN"
	if world == SceneRouter.World.SURFACE:
		local["DEV_CH2_STEAM_UNIT_01"] = "NORMAL"
		local["FP_STEAM_VALVE_01"] = true
	else:
		local["ritual_circle_stable"] = true
	state["story"]["stage"] = "followup"
	GameSession.record_story_node(&"M2-001")
	GameSession.story_checkpoint()
	_read(state, _chapter_two_line(world, "restored"), WORKSHOP, world)


static func _work_anomaly_id(world: int) -> String:
	return "EV_CH2_MECH_ARM_STEAM" if world == SceneRouter.World.SURFACE else "EV_CH2_AUTOMATON_MAGIC"


static func _followup(state: Dictionary, world: int) -> void:
	var facility := SceneRouter.RESTAURANT
	var local := _profile(state, world)
	var seen_here: bool = local.get("work_interrupted", false)
	var beat := "followup" if seen_here else "followup_remote"
	_read(state, _chapter_two_line(world, beat), facility, world, func() -> void:
		local["discussed_anomaly"] = true
		state["story"]["stage"] = MIRROR_OPEN_STAGE
		_early(state)["glimpse_resume"] = {"world": world, "step": 0}
		DayWork.unlock_iron_sample(state)
		GameSession.record_story_node(&"ST2-001")
		GameSession.story_checkpoint()
		resume_glimpse(state, world)
	)


static func resume_glimpse(state: Dictionary, current_world: int) -> bool:
	var early := _early(state)
	if early.get("glimpse_running", false) or SceneRouter.is_changing_scene() or UIManager.has_modal():
		return false
	var resume: Dictionary = early.get("glimpse_resume", {})
	if resume.is_empty():
		early["glimpse_resume"] = {"world": current_world, "step": 0}
	elif not resume.has("world"):
		# The old four-scene sequence saved inner mirror, surface mirror, surface follow-up, inner follow-up.
		var old_step := clampi(int(resume.get("step", 0)), 0, 3)
		var world := SceneRouter.World.SURFACE if old_step in [1, 2] else SceneRouter.World.INNER
		early["glimpse_resume"] = {"world": world, "step": int(old_step >= 2)}
	_play_glimpse_step(state)
	return true


static func _play_glimpse_step(state: Dictionary) -> void:
	var early := _early(state)
	var resume: Dictionary = early["glimpse_resume"]
	var step := clampi(int(resume.get("step", 0)), 0, GLIMPSE_STEPS.size() - 1)
	var world := int(resume["world"])
	var facility: StringName = GLIMPSE_STEPS[step][0]
	var beat: String = GLIMPSE_STEPS[step][1]
	early["glimpse_running"] = true
	if not SceneRouter.is_at_location(facility, world):
		await SceneRouter.open_story_cutaway(facility, world)
	if not SceneRouter.is_at_location(facility, world):
		_reset_glimpse(state)
		return
	if facility == MIRROR and not await _walk_to_glimpse_mirror():
		_reset_glimpse(state)
		return
	var scene := SceneRouter.get_tree().current_scene
	var options := {
		"allow_shift": false,
		"on_cancel": _pause_glimpse.bind(state),
	}
	if facility == MIRROR:
		options["after_line"] = _present_glimpse_line.bind(state, scene, world)
	var advance := _advance_glimpse.bind(state, step)
	if not _read(state, _chapter_two_line(world, beat), facility, world, advance, options):
		_reset_glimpse(state)


static func _walk_to_glimpse_mirror() -> bool:
	var scene := SceneRouter.get_tree().current_scene
	var resident := scene.get_node_or_null("Interface/Resident") as FacilityActor
	if resident == null or not scene.has_method(&"start_glimpse_approach"):
		return true
	var walk_overlay := Control.new()
	UIManager.mount_modal(walk_overlay, func(_event: InputEvent) -> bool: return true)
	walk_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.call(&"start_glimpse_approach")
	var tree := SceneRouter.get_tree()
	while is_instance_valid(resident) and tree.current_scene == scene and resident.is_walking_cinematically():
		await tree.process_frame
	UIManager.unmount_modal(walk_overlay)
	walk_overlay.queue_free()
	return is_instance_valid(scene) and tree.current_scene == scene


static func _present_glimpse_line(line: int, state: Dictionary, scene: Node, world: int) -> void:
	var visible := line > 0 and line < 5
	if _early(state).get("glimpse_visible", false) != visible:
		_early(state)["glimpse_visible"] = visible
		GameSession.state_changed.emit()
	if line == (2 if world == SceneRouter.World.INNER else 1) and scene.has_method(&"play_glimpse_reaction"):
		scene.call(&"play_glimpse_reaction")


static func _advance_glimpse(state: Dictionary, step: int) -> void:
	var early := _early(state)
	var resume: Dictionary = early["glimpse_resume"]
	if step + 1 == GLIMPSE_STEPS.size():
		var world := int(resume["world"])
		early.erase("glimpse_resume")
		_finish_glimpse(state, world)
		return
	resume["step"] = step + 1
	_reset_glimpse(state)
	GameSession.story_checkpoint()
	_play_glimpse_step(state)


static func _pause_glimpse(state: Dictionary) -> void:
	_reset_glimpse(state)
	GameSession.story_checkpoint()


static func _finish_glimpse(state: Dictionary, world: int) -> void:
	state["story"]["stage"] = "rest"
	_reset_glimpse(state)
	GameSession.record_story_node(&"EV2-001")
	await SceneRouter.return_to_map(world)
	GameSession.story_checkpoint()


static func _reset_glimpse(state: Dictionary) -> void:
	_early(state).erase("glimpse_running")
	_early(state).erase("glimpse_visible")
	GameSession.state_changed.emit()


static func _offer_rest(state: Dictionary, world: int) -> void:
	var id := StringName("v2_ch%d_%s_rest" % [state["story"]["chapter"], world_key(world)])
	DialogueSystem.start(id, HUB, world, {}, Callable(), true, {
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index == 0:
				GameSession.rest(),
	})


static func _read(
	state: Dictionary, id: StringName, facility: StringName, world: int, finished := Callable(),
	options: Dictionary = {},
) -> bool:
	var local := _profile(state, world)
	if not local.has("lines"):
		local["lines"] = {}
	var lines: Dictionary = local["lines"]
	var key := String(id)
	var complete := func() -> void:
		lines.erase(key)
		if finished.is_valid():
			finished.call()
	var callbacks := options.duplicate()
	var after_line: Callable = options.get("after_line", Callable())
	var cursor := int(lines.get(key, 0))
	var revised_briefing := id == &"v2_ch2_inner_briefing"
	# The final briefing adds two lines before the work order.
	if revised_briefing and cursor >= 9 and not local.get("briefing_dialogue_revised", false):
		cursor += 2
	callbacks["line"] = cursor
	callbacks["on_line"] = func(_world: int, index: int) -> void:
		lines[key] = index
		if revised_briefing:
			local["briefing_dialogue_revised"] = true
		if after_line.is_valid():
			after_line.call(index)
	return DialogueSystem.start(id, facility, world, {}, complete, true, callbacks)


static func _chapter_two_line(world: int, beat: String) -> StringName:
	return StringName("v2_ch2_%s_%s" % [world_key(world), beat])
