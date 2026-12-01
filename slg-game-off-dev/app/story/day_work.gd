extends RefCounted

const SURFACE := SceneRouter.World.SURFACE
const INNER := SceneRouter.World.INNER
const HUB := &"hub"
const WORKSHOP := &"workshop"
const RESTAURANT := SceneRouter.RESTAURANT
const POLICE_LUNCH := "O1-001"
const CROP := "O1-002"
const IRON := "O2-001"
const FLIGHT := "R1-001"
const CARGO := "R2-001"
const FARM := "R2-002"
const STORAGE := "R2-003"
const ANIMAL := "R2-004"
const MEAL := "R2-005"
const IRON_REPEAT := "R3-001"
const PERIODIC := [FLIGHT, CARGO, FARM, STORAGE, ANIMAL, MEAL, IRON_REPEAT]
const FIRST_CHAPTER := {
	CROP: 1, IRON: 2, FLIGHT: 2, CARGO: 3, FARM: 3,
	STORAGE: 3, ANIMAL: 2, MEAL: 3, IRON_REPEAT: 3,
}
const TITLES := {
	POLICE_LUNCH: "警察的午餐",
	CROP: "菜地冻伤调和",
	IRON: "铁叶与黑水",
	FLIGHT: "飞空艇航行稳定性维护",
	CARGO: "货运升降台检修",
	FARM: "农田灌溉",
	STORAGE: "受潮货物处理",
	ANIMAL: "驮兽安抚",
	MEAL: "船员的餐食",
	IRON_REPEAT: "新的铁叶异变",
}
const TAKE_TASK := {
	POLICE_LUNCH: "在卡格维尔的餐馆与警察交谈，接下他的点餐。",
	CROP: "到卡格维尔的空港站房，听农户说明菜地的情况。",
	FLIGHT: "到卡格维尔的空港站房查看飞空艇工作报告。",
	CARGO: "到卡格维尔的空港站房查看货运部门的报告。",
	FARM: "到卡格维尔的空港站房听农户说明农田的情况。",
	STORAGE: "到卡格维尔的空港站房查看仓储部门的报告。",
	ANIMAL: "到卡格维尔的空港站房听兽栏管理员说明情况。",
	MEAL: "到卡格维尔的餐馆听船员点餐。",
	IRON_REPEAT: "到卡格维尔的餐馆和猎户交谈，接下他带来的新样本。",
}
const DO_TASK := {
	POLICE_LUNCH: "在卡格维尔的餐馆为警察选配主菜和佐料，然后上菜。",
	CROP: "到阿美希特的魔药房，在炼药台调制菜地霜害药剂。",
	IRON: "到阿美希特的魔药房，在炼药台调和铁叶和黑水。",
	IRON_REPEAT: "到阿美希特的魔药房，在炼药台调和新样本。",
	CARGO: "到卡格维尔的机修所检修货运升降台。",
	FARM: "到阿美希特的炼金工坊处理农田灌溉委托。",
	STORAGE: "到阿美希特的炼金工坊处理仓储区域的湿气。",
	ANIMAL: "到阿美希特的炼金工坊处理驮兽安抚委托。",
	MEAL: "在卡格维尔的餐馆为船员选配主菜和佐料，然后上菜。",
}
const HUNTER_CLUE_SURFACE := "最近林地里有棵老树，叶子变得像铁片一样，树根还渗出黑水。我把一小瓶样本带来了。最近我自己也总觉得胸口发沉，像有块铁压着。"
const HUNTER_CLUE_INNER := "林子里那棵老树，叶子硬得像铁片，树根还往外渗黑水。我装了一小瓶，您看看。还有件怪事，这几天我总觉得胸口发沉，像压了块铁。"
const IRON_SAMPLE := "BLACK_WATER_SAMPLE_01"
const IRON_REPEAT_SAMPLE := "BLACK_WATER_SAMPLE_REPEAT"


static func task_entries(state: Dictionary, world: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var story: Dictionary = state["story"]
	if story["chapter"] == 0 or story["completed"].has("ST4-001"):
		return result

	var lunch: Dictionary = state.get("early", {}).get("surface", {})
	if story["chapter"] == 1 and story["stage"] == "escort" and lunch.get("escort_step") == "offer":
		var legacy_phase := "ACTIVE" if lunch.has("lunch_draft") else "OFFERED"
		var phase: String = lunch.get("police_lunch_status", legacy_phase)
		if phase in ["OFFERED", "ACTIVE"]:
			result.append(_task_entry(POLICE_LUNCH, phase, {}, world, POLICE_LUNCH))

	var work: Dictionary = state.get("day_work", {})
	for task: String in [CROP, IRON] + PERIODIC:
		var phase := _phase(state, task)
		if phase not in ["OFFERED", "ACTIVE"]:
			continue
		var entry: Dictionary = work.get(task, {})
		var notification_key := "%s:%d" % [task, int(entry.get("offered_day", 0))]
		if task == FLIGHT and entry.get("variant") == "COMBINED" and entry.get("repair_done", false):
			notification_key += ":weather"
		result.append(_task_entry(task, phase, entry, world, notification_key))
	return result


static func _task_entry(task: String, phase: String, entry: Dictionary, world: int, notification_key: String) -> Dictionary:
	var destination := WORKSHOP
	var target_world := INNER
	if task in [POLICE_LUNCH, MEAL]:
		destination = RESTAURANT
		target_world = SURFACE
	elif task in [IRON, IRON_REPEAT]:
		destination = RESTAURANT
		if phase == "OFFERED":
			target_world = SURFACE if task == IRON_REPEAT else world
	elif phase == "OFFERED":
		destination = HUB
		target_world = SURFACE
	elif task == CROP:
		destination = RESTAURANT
	elif task == CARGO or (task == FLIGHT and not _flight_weather_due(entry)):
		target_world = SURFACE
	return {
		"id": StringName(task),
		"title": TITLES[task],
		"summary": _task_summary(task, phase, entry, world),
		"destination": destination,
		"destination_world": target_world,
		"required": false,
		"status": "待接取" if phase == "OFFERED" else "进行中",
		"notification_key": notification_key,
	}


static func _task_summary(task: String, phase: String, entry: Dictionary, world: int) -> String:
	if phase == "OFFERED":
		if task == IRON:
			if world == INNER:
				return "到魔药房和守林人交谈，接下他带来的样本。"
			return "到餐馆和猎户交谈，接下他带来的样本。"
		return TAKE_TASK[task]
	if task == FLIGHT:
		match entry.get("variant"):
			"WEATHER":
				return "到阿美希特的炼金工坊处理航线风场。"
			"COMBINED":
				if entry.get("repair_done", false):
					return "稳定装置已修好。到阿美希特的炼金工坊处理航线风场。"
				return "先到卡格维尔的机修所检修稳定装置，再到阿美希特的炼金工坊处理航线风场。"
		return "到卡格维尔的机修所检修飞空艇稳定装置。"
	return DO_TASK[task]


static func _flight_weather_due(entry: Dictionary) -> bool:
	var variant: String = entry.get("variant", "")
	return variant == "WEATHER" or (variant == "COMBINED" and entry.get("repair_done", false))


static func handle_morning(state: Dictionary) -> void:
	var chapter: int = state["story"]["chapter"]
	if chapter < 2 or chapter >= 4:
		return
	var work := _book(state)
	var day := GameSession.day_number()
	if int(work.get("rolled_day", 0)) == day:
		return
	work["rolled_day"] = day
	var spawned := 0
	for task: String in PERIODIC:
		if spawned == 2:
			break
		if chapter < FIRST_CHAPTER[task] or not _task_unlocked(state, task):
			continue
		var entry: Dictionary = work.get(task, {})
		if entry.get("phase") in ["ACTIVE", "OFFERED"] or day < int(entry.get("next_day", 0)):
			continue
		var chance := 0.20 if task == IRON_REPEAT else 0.30
		if randf() >= chance:
			if task == FLIGHT:
				entry["next_day"] = day + 3
				work[task] = entry
			continue
		var next := {"phase": "OFFERED", "offered_day": day}
		if task == FLIGHT:
			next["variant"] = ["MECHANICAL", "WEATHER", "COMBINED"][randi_range(0, 2)]
		if task == MEAL and entry.has("last_meal_record"):
			next["last_meal_record"] = entry["last_meal_record"]
		work[task] = next
		spawned += 1


static func unlock_iron_sample(state: Dictionary) -> void:
	var work := _book(state)
	if not work.has(IRON):
		work[IRON] = {"phase": "OFFERED"}


static func is_task_completed(state: Dictionary, task: StringName) -> bool:
	if task == StringName(POLICE_LUNCH):
		return state.get("early", {}).get("surface", {}).get("police_lunch_status") == "COMPLETED"
	return _phase(state, String(task)) in ["COMPLETED", "COOLDOWN"]


static func iron_sample_active(state: Dictionary) -> bool:
	return _phase(state, IRON) == "ACTIVE" or _phase(state, IRON_REPEAT) == "ACTIVE"


static func sailor_visit_active(state: Dictionary) -> bool:
	return _phase(state, MEAL) in ["OFFERED", "ACTIVE"]


static func talk_to_sailor(state: Dictionary) -> void:
	match _phase(state, MEAL):
		"OFFERED":
			_offer_meal(state)
		"ACTIVE":
			_serve_lunch(state, MEAL)


static func hunter_interaction(state: Dictionary, world: int) -> Callable:
	var work: Dictionary = state.get("day_work", {})
	for task in [IRON, IRON_REPEAT]:
		if _phase(state, task) == "OFFERED" and (task == IRON or world == SURFACE):
			return _offer_iron.bind(state, task, world)
	if world == SURFACE:
		for task in [IRON, IRON_REPEAT]:
			if _phase(state, task) in ["COMPLETED", "COOLDOWN"] and not work[task].get("reported", false):
				return _iron_feedback.bind(state, task)
	return Callable()


static func actions_at(state: Dictionary, facility: StringName, world: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if int(state["story"]["chapter"]) == 0:
		return entries
	var work: Dictionary = state.get("day_work", {})
	if facility == HUB and world == SURFACE:
		_station_actions(state, entries, work)
	elif facility == WORKSHOP:
		_workshop_actions(state, entries, world, work)
	elif facility == RESTAURANT:
		if world == SURFACE:
			_restaurant_actions(state, entries, work)
		else:
			_potion_actions(state, entries)
	return entries


static func _station_actions(state: Dictionary, entries: Array[Dictionary], work: Dictionary) -> void:
	var crop_phase := _phase(state, CROP)
	if crop_phase == "OFFERED":
		entries.append(_action("听听农户的来意", _offer_crop.bind(state)))
	if crop_phase == "COMPLETED" and not work[CROP].get("reported", false):
		entries.append(_action("问问农户的近况", _crop_feedback.bind(state)))
	for task in [FLIGHT, CARGO, FARM, STORAGE, ANIMAL]:
		var phase := _phase(state, task)
		if phase == "OFFERED":
			entries.append(_action(TITLES[task], _show_report.bind(state, task)))
		elif phase == "COOLDOWN" and not work[task].get("reported", false):
			entries.append(_action(String(TranslationServer.translate("查看%s的回执")) % TranslationServer.translate(TITLES[task]), _report_resolved.bind(state, task)))


static func _workshop_actions(state: Dictionary, entries: Array[Dictionary], world: int, work: Dictionary) -> void:
	if _phase(state, FLIGHT) == "ACTIVE":
		var flight: Dictionary = work[FLIGHT]
		var variant: String = flight["variant"]
		if world == SURFACE and variant in ["MECHANICAL", "COMBINED"] and not flight.get("repair_done", false):
			entries.append(_action("检修飞空艇稳定装置", _open_repair.bind(state, FLIGHT)))
		if world == INNER and _flight_weather_due(flight):
			entries.append(_action("处理航线风场", _open_spell.bind(state, FLIGHT)))
	if world == SURFACE and _phase(state, CARGO) == "ACTIVE":
		entries.append(_action("检修货运升降台", _open_repair.bind(state, CARGO)))
	if world == INNER:
		for task in [FARM, STORAGE, ANIMAL]:
			if _phase(state, task) == "ACTIVE":
				entries.append(_action(TITLES[task], _open_spell.bind(state, task)))
		entries.append(_action("使用法阵", _open_spell.bind(state, "")))
	else:
		entries.append(_action("检修工作台", _open_repair.bind(state, "")))


static func _restaurant_actions(state: Dictionary, entries: Array[Dictionary], work: Dictionary) -> void:
	for task in [IRON, IRON_REPEAT]:
		var phase := _phase(state, task)
		if phase == "OFFERED":
			entries.append(_action("和猎户聊聊", _offer_iron.bind(state, task, SURFACE)))
		elif phase in ["COMPLETED", "COOLDOWN"] and not work[task].get("reported", false):
			var caption := "问问新样本的结果" if task == IRON_REPEAT else "问问猎户的近况"
			entries.append(_action(caption, _iron_feedback.bind(state, task)))
	var meal_phase := _phase(state, MEAL)
	if meal_phase == "OFFERED":
		entries.append(_action("听听船员的点餐", _offer_meal.bind(state)))
	elif meal_phase == "ACTIVE":
		entries.append(_action("给船员上菜", _serve_lunch.bind(state, MEAL)))
	entries.append(_action("准备餐食", _serve_lunch.bind(state, "")))


static func _potion_actions(state: Dictionary, entries: Array[Dictionary]) -> void:
	if _phase(state, CROP) == "ACTIVE":
		entries.append(_action("调制菜地霜害药剂", _open_crop_mixture.bind(state)))
	for task in [IRON, IRON_REPEAT]:
		var phase := _phase(state, task)
		if phase == "OFFERED" and task == IRON:
			entries.append(_action("和守林人聊聊", _offer_iron.bind(state, task, INNER)))
		elif phase == "ACTIVE":
			entries.append(_action("调和铁叶和黑水" if task == IRON else "调和新样本", _open_iron_mixture.bind(state, task)))
	entries.append(_action("查阅药剂配方", _brew_book.bind(state)))


static func _offer_crop(state: Dictionary) -> void:
	_choose_authored(&"v2_ch1_crop_offer", HUB, SURFACE, func() -> void:
		_book(state)[CROP] = {"phase": "ACTIVE", "crop_frost_status": "ACTIVE"}
		GameSession.state_changed.emit(),
	)


static func _crop_feedback(state: Dictionary) -> void:
	DialogueSystem.start(&"v2_ch1_crop_resolved", HUB, SURFACE, {}, func() -> void:
		_book(state)[CROP]["reported"] = true,
		true,
	)


static func _open_crop_mixture(state: Dictionary) -> void:
	_run(state, CROP, &"alchemy", _crop_profile(), func(_draft: Dictionary) -> void:
		_book(state)[CROP] = {"phase": "COMPLETED", "crop_frost_status": "RESOLVED", "alchemy_success": true}
		GameSession.record_story_node(&"O1-002")
		say("主角", "药剂调好了。之后回站房问问农户的菜怎么样了。", RESTAURANT, INNER),
	)


static func _crop_profile() -> Dictionary:
	return {
		"title": "菜地冻伤调和",
		"case": "霜伤叶片",
		"brief": "菜地反复结霜。参考冻伤叶样，让药剂的活性和调和度都达标。",
		"guide": "每次换一种材料，观察光点的移动。",
		"correct": {"base": 0, "catalyst": 0},
		"wrong": "叶上的薄霜仍在扩散。换一组材料看看。",
		"options": [
			{
				"id": "base", "label": "基底药材", "choices": ["火绒花", "雾铃花", "月露草"],
				"icons": ["", "alchemy/materials/mist_bell_unlocked", ""],
			},
			{
				"id": "catalyst", "label": "调和辅料", "choices": ["暖根粉", "苦胆汁", "银叶露"],
				"icons": ["", "alchemy/materials/bitter_gall_unlocked", ""],
			},
		],
		"material_effects": {
			"base": [Vector2(0.18, 0.29), Vector2(-0.24, 0.02), Vector2(-0.16, 0.58)],
			"catalyst": [Vector2(0.03, 0.07), Vector2(-0.12, -0.23), Vector2(0.33, 0.44)],
		},
	}


static func _offer_iron(state: Dictionary, task: String, world: int) -> void:
	var work := _book(state)
	var clue := HUNTER_CLUE_SURFACE if world == SURFACE else HUNTER_CLUE_INNER
	if task == IRON_REPEAT:
		clue = "上次那棵树的情况已经好转了。不过，另一处也出现了相似的变化。我把新的样本带来了。"
	var accepted := func() -> void:
		var entry: Dictionary = work[task]
		entry["phase"] = "ACTIVE"
		entry["abnormal_clue"] = clue
		entry["npc_id"] = "NPC_HUNTER_WARDEN_01"
		entry["source_world"] = world
		entry["sample"] = IRON_SAMPLE if task == IRON else IRON_REPEAT_SAMPLE
		entry["sample_status"] = "PROVIDED"
		GameSession.state_changed.emit()
		var handover := "猎户将密封样本交给主角。" if world == SURFACE else "守林人将密封的黑水样本交给主角。"
		var handover_en := "The hunter hands over the sealed sample." if world == SURFACE else "The forester hands the sealed black water sample to the protagonist."
		say("旁白", handover, RESTAURANT, world, Callable(), {}, handover_en)
	if task == IRON:
		var id := &"v2_ch2_surface_hunter" if world == SURFACE else &"v2_ch2_inner_hunter"
		_choose_authored(id, RESTAURANT, world, accepted)
	else:
		offer("猎户", [
			{"zh_CN": clue}, {"speaker": "player", "zh_CN": "把样本交给我吧。我来处理。"},
		], RESTAURANT, world, "收下黑水样本", accepted)


static func _open_iron_mixture(state: Dictionary, task: String) -> void:
	var profile := _iron_profile()
	var entry: Dictionary = _book(state)[task]
	profile["brief"] = entry.get("abnormal_clue", profile["brief"])
	if entry.get("sample") == IRON_REPEAT_SAMPLE:
		profile["options"][1]["choices"][1] = "新黑水样本"
	_run(state, task, &"alchemy", profile, func(_draft: Dictionary) -> void:
		entry["iron_tree_event"] = "RESOLVED"
		entry["alchemy_success"] = true
		if task == IRON:
			entry["phase"] = "COMPLETED"
			entry.erase("draft")
			GameSession.record_story_node(&"O2-001")
		else:
			_finish_periodic(state, task)
		say("主角", "叶片的铁锈消退了。这次的药剂可以用了。", RESTAURANT, INNER),
	)


static func _iron_profile() -> Dictionary:
	return {
		"title": "铁锈异物调和",
		"case": "问诊记录",
		"brief": "样本叶片上结了一层铁锈。用采自树根的黑水观察药液反应。",
		"correct": {"base": 0, "sample": 1, "catalyst": 0},
		"wrong": "铁锈没有完全消退，药液的稳定程度还有变化。可以换一组材料。",
		"options": [
			{"id": "base", "label": "基底药材", "choices": ["雾铃花", "安神草", "雾露草"]},
			{"id": "sample", "label": "表之质", "choices": ["不添加", "黑水样本", "星莓样本"]},
			{"id": "catalyst", "label": "调和辅料", "choices": ["苦胆汁", "月伞菇", "霜棱晶"]},
		],
		"material_effects": {
			"base": [Vector2(0.14, 0.45), Vector2(0.62, 0.30), Vector2(-0.42, -0.12)],
			"sample": [Vector2.ZERO, Vector2(0.36, -0.28), Vector2(0.15, -0.63)],
			"catalyst": [Vector2(-0.1, 0.17), Vector2(-0.28, 0.51), Vector2(0.34, -0.13)],
		},
	}


static func _iron_feedback(state: Dictionary, task: String) -> void:
	var message := "胸口总算没那么沉了。那棵树也比前些天见好了。"
	if task == IRON_REPEAT:
		message = "另一处的叶片也慢慢软和下来了。这次麻烦您了。"
	say("猎户", message, RESTAURANT, SURFACE, func() -> void:
		_book(state)[task]["reported"] = true
		GameSession.state_changed.emit(),
	)


static func _show_report(state: Dictionary, task: String) -> void:
	var voice := "货运部门工作人员"
	var message := "货运升降台的传动链条疑似卡滞，设备组件已经送到机修所，希望能尽快安排检修。"
	var reply := "我知道了，我会去机修所检查。"
	var assistant_summary := ""
	match task:
		FLIGHT:
			voice = "飞空艇工作人员"
			match String(_book(state)[task]["variant"]):
				"MECHANICAL":
					message = "运输飞空艇的稳定装置出现松动，相关部件已经送到机修所，想请您协助检查。"
					reply = "我会去机修所看看，先把稳定装置的问题处理好。"
				"WEATHER":
					voice = "航行人员"
					message = "一条运输航线附近的风势偏强，我们整理了异常记录，希望能请您帮忙处理。"
					reply = "我会查看相关记录，再去炼金工坊处理航线风场。"
					assistant_summary = "一条运输航线附近的风势偏强，航行人员提交了异常记录。"
				_:
					message = "稳定装置和航线风况都有问题，相关资料已经整理完毕，想请您一并处理。"
					reply = "我会按顺序检查设备，再处理风场。"
					assistant_summary = "稳定装置和航线风况都有问题，相关资料已经整理完毕。"
		FARM:
			voice = "农户"
			message = "田里的作物已经有些撑不住了，能不能请你帮忙想想办法？"
			reply = "我知道了。"
		STORAGE:
			voice = "仓储部门工作人员"
			message = "仓储区域持续受潮，部分货物已经受到影响。能否请您帮忙调整那里的环境？"
			reply = "我会处理，尽量让存放区域恢复干燥。"
		ANIMAL:
			voice = "兽栏管理员"
			message = "驮兽连着几晚受惊，今天还是没法安静地歇息。能请您帮我们照看一下吗？"
			reply = "我会去炼金工坊想个法子。"
	var lines := [{"zh_CN": message}]
	if not assistant_summary.is_empty():
		lines.append({"speaker_id": "assistant", "zh_CN": assistant_summary})
	var player_reply := {"speaker": "player", "zh_CN": reply}
	if task == FARM:
		player_reply["en"] = "I'll see what I can do."
	lines.append(player_reply)
	offer(voice, lines, HUB, SURFACE, "接受委托", func() -> void:
		_book(state)[task]["phase"] = "ACTIVE"
		GameSession.state_changed.emit(),
		{"assistant": {"name": {"zh_CN": "机械姬"}, "portraits": {
			"surface": "res://assets/art/characters/mechanical_surface_portrait.png",
		}}},
	)


static func _report_resolved(state: Dictionary, task: String) -> void:
	var lines := {
		FLIGHT: "前辈，工作人员来信确认，稳定装置或航线风况已经恢复正常。",
		CARGO: "前辈，货运升降台已经恢复运行。",
		FARM: "托您的福，雨下下来以后，田里的苗总算缓过来了。",
		STORAGE: "前辈，仓储区域已经恢复干燥，余下的货物可以正常入库。",
		ANIMAL: "驮兽已经能安静地休息了。有它们在，明早的车队就能按时出发。",
	}
	var who := "农户" if task == FARM else ("兽栏管理员" if task == ANIMAL else "机械姬")
	if task == FLIGHT:
		match _book(state)[task]["variant"]:
			"MECHANICAL":
				lines[FLIGHT] = "前辈，飞空艇工作人员来信确认，稳定装置已经恢复正常。"
			"WEATHER":
				lines[FLIGHT] = "前辈，航行人员来信确认，航线风势已经缓和。"
			"COMBINED":
				lines[FLIGHT] = "前辈，工作人员来信确认，稳定装置和航线风况都已恢复正常。"
	say(who, lines[task], HUB, SURFACE, func() -> void: _book(state)[task]["reported"] = true)


static func _open_repair(state: Dictionary, task: String) -> void:
	var config := {}
	if task in [FLIGHT, CARGO]:
		var cargo := task == CARGO
		config = {
			"title": TITLES[task],
			"case": "设备症状",
			"brief": "升降台运行至中段时卡滞，传动处伴随连续摩擦声。" if cargo else "稳定装置运行时出现连续震动，固定结构有松动。",
			"inspect": "传动装置有磨损，固定件上能看到新鲜的擦痕。" if cargo else "装置的转动结构没有卡住，震动主要来自连接处。",
			"correct": {"part": 0, "tool": 0},
			"wrong": "设备的异响仍然存在。重新检查磨损和固定处，再更换选配。",
			"options": [
				{"id": "part", "label": "替换零件", "choices": ["传动链条" if cargo else "固定螺栓", "传动齿轮", "密封垫圈"], "icons": ["repair/part_gear", "repair/part_gear", "repair/part_washer"]},
				{"id": "tool", "label": "维修工具", "choices": ["扳手", "螺丝刀", "锤子"], "icons": ["repair/tool_wrench", "repair/tool_screwdriver", "repair/tool_hammer"]},
			],
		}
	_run(state, task, &"repair", config, _repair_done.bind(state, task))


static func _repair_done(_draft: Dictionary, state: Dictionary, task: String) -> void:
	if task == "":
		say("主角", "设备运转平稳了。", WORKSHOP, SURFACE)
		return
	var entry: Dictionary = _book(state)[task]
	entry.erase("draft")
	entry["fault_point_repaired"] = true
	entry["repair_done"] = true
	if task == CARGO:
		entry["DEV_CARGO_LIFT_01"] = "NORMAL"
		entry["FP_CARGO_CHAIN_01"] = true
		_store_effect(state, "DEV_CARGO_LIFT_01", "NORMAL")
	else:
		entry["FP_STABILIZER_FIX_01"] = true
		_store_effect(state, "DEV_AIRSHIP_STABILIZER_01", "NORMAL")
		if entry["variant"] == "COMBINED":
			GameSession.state_changed.emit()
			say("主角", "稳定装置修好了。航线风场的记录还要再处理。", WORKSHOP, SURFACE)
			return
	_finish_periodic(state, task)
	say("主角", "设备的异响消失了，工单可以结了。", WORKSHOP, SURFACE)


static func _open_spell(state: Dictionary, task: String) -> void:
	var config := {}
	if task != "":
		var requested := {FLIGHT: 0, FARM: 4, STORAGE: 3, ANIMAL: 2}
		var cases := {
			FLIGHT: "运输航线附近风势偏强，飞行员报告持续侧风。",
			FARM: "作物已开始萎蔫，农户请求调节田地附近的天气。",
			STORAGE: "仓储区域湿气久久不散，货物需要干燥的环境。",
			ANIMAL: "兽栏的驮兽迟迟无法安静歇息，需要稳定周围的魔力。",
		}
		config = {
			"title": TITLES[task],
			"case": "术式工单",
			"brief": cases[task],
			"correct": {"spell": requested[task]},
			"wrong": "法阵接上了，但效果和委托要求不同。可以换一种术式再试。",
		}
	_run(state, task, &"ritual", config, func(_draft: Dictionary) -> void:
		if task != "":
			var entry: Dictionary = _book(state)[task]
			entry["spell_success"] = true
			match task:
				FLIGHT:
					entry["weather_done"] = true
					entry["ENV_AIR_ROUTE_01"] = "WIND_CALM"
					_store_effect(state, "ENV_AIR_ROUTE_01", "WIND_CALM")
				FARM:
					entry["ENV_FARM_ZONE_01"] = "RAIN"
					_store_effect(state, "ENV_FARM_ZONE_01", "RAIN")
				STORAGE:
					entry["ENV_CARGO_STORAGE_01"] = "CLEAR"
					_store_effect(state, "ENV_CARGO_STORAGE_01", "CLEAR")
				ANIMAL:
					entry["transport_animals"] = "CALM"
					_store_effect(state, "transport_animals", "CALM")
			_finish_periodic(state, task)
		say("主角", "术式稳定生效了。", WORKSHOP, INNER),
	)


static func _offer_meal(state: Dictionary) -> void:
	offer("船员", [
		{"zh_CN": "刚跑完一趟长途航线，胃里不太舒服。能给我来份热乎、清淡一点的东西吗？"},
		{"speaker": "player", "zh_CN": "没问题，我给你准备一份热乎、清淡的。"},
	], RESTAURANT, SURFACE, "准备餐食", func() -> void:
		_book(state)[MEAL]["phase"] = "ACTIVE"
		GameSession.state_changed.emit()
		_serve_lunch(state, MEAL),
	)


static func _serve_lunch(state: Dictionary, task: String) -> void:
	var config := {
		"case": "餐馆备餐",
		"brief": "选一份主菜和一种佐料，然后上菜。",
		"accept_any": true,
	}
	if task == MEAL:
		config.merge({
			"title": TITLES[MEAL], "case": "船员的点餐",
			"brief": "刚跑完一趟长途航线，胃里不太舒服。能给我来份热乎、清淡一点的东西吗？",
			"guide": "选一份主菜和一种佐料，然后上菜。",
		}, true)
	_run(state, task, &"meal", config, func(draft: Dictionary) -> void:
		if task == MEAL:
			_book(state)[task]["npc_id"] = "NPC_CREW_01"
			_book(state)[task]["meal_served"] = true
			_book(state)[task]["last_meal_record"] = draft
			_finish_periodic(state, task)
			var feedback := "热乎，味道也清淡，正合胃口。多谢您。"
			if draft.get("dish") == 2:
				feedback = "这碗吃着有些凉。不过，多谢您帮我安排午饭。"
			elif draft.get("dish") == 1:
				feedback = "这肉很香，今天肚子还不太舒坦。我慢慢吃。"
			elif draft.get("seasoning") in [1, 2]:
				feedback = "好热乎。这次佐料味道挺重，我慢慢吃。"
			say("船员", feedback, RESTAURANT, SURFACE)
		else:
			say("主角", "菜送出去了。", RESTAURANT, SURFACE),
	)


static func _brew_book(state: Dictionary) -> void:
	var recipes := {
		"crop": "风寒缓释药剂", "iron": "铁锈异物调和剂", "sleep": "安神药剂", "wine": "酒", "tea": "茶",
	}
	if not _task_unlocked(state, CROP):
		recipes.erase("crop")
	if _phase(state, IRON) != "COMPLETED":
		recipes.erase("iron")
	var options := recipes.keys()
	var choices: Array[Dictionary] = []
	for recipe: String in options:
		choices.append({"zh_CN": recipes[recipe], "next": "close"})
	choices.append({"zh_CN": "合上配方簿", "next": "close", "refusal": true})
	var data := {
		"id": "brew_recipes",
		"speaker_name": {"zh_CN": "炼药师"},
		"entry": "selection",
		"blocks": {
			"selection": {"lines": [{"zh_CN": "今天想调制哪一种？"}], "choices": choices},
			"close": {"lines": [{"zh_CN": "好。"}]},
		},
	}
	DialogueSystem.start_definition(data, RESTAURANT, INNER, Callable(), {
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index < options.size():
				var recipe: String = options[index]
				_brew_free(recipe, recipes[recipe]),
	})


static func _brew_free(recipe: String, label: String) -> void:
	var config := {}
	match recipe:
		"crop":
			config = _crop_profile()
		"iron":
			config = _iron_profile()
		"sleep":
			config = {
				"case": "药剂配方",
				"brief": "安神药剂的活性和调和度都需达标。",
				"guide": "更换材料，让光点落入合格区。",
				"correct": {"base": 1, "catalyst": 0},
				"options": [
					{"id": "base", "label": "基底药材", "choices": ["雾铃花", "安神草", "雾露草"]},
					{"id": "catalyst", "label": "调和辅料", "choices": ["苦胆汁", "月伞菇", "霜棱晶"]},
				],
			}
		"wine", "tea":
			var tea := recipe == "tea"
			config = {
				"case": "饮品",
				"brief": "选一份茶叶，加水冲泡。" if tea else "选一份酿料，再决定加入哪种香料。",
				"guide": "选好茶叶与辅料，然后冲泡。" if tea else "选好酿料与辅料，然后调制。",
				"action": "冲泡" if tea else "调制",
				"accept_any": true,
				"drink": true,
				"options": [
					{
						"id": "base", "label": "基底",
						"choices": ["红茶", "雾铃花茶", "月露草茶"] if tea else ["麦芽", "蜜酿", "星莓"],
						"icons": [],
					},
					{"id": "catalyst", "label": "辅料", "choices": ["清泉水", "蜂蜜", "不加香料"], "icons": []},
				],
			}
	config["title"] = label
	GameSession.open_story_exercise(&"alchemy", config, func(_draft: Dictionary) -> void:
		say("主角", "这份%s调好了。" % label, RESTAURANT, INNER, Callable(), {},
			"The %s is ready." % String(TranslationServer.translate(label)).to_lower()),
	)


static func _run(
	state: Dictionary, task: String, mode: StringName, config: Dictionary, solved: Callable,
) -> void:
	if not task.is_empty():
		var entry: Dictionary = _book(state)[task]
		config["draft"] = entry.get("draft", {})
		config["on_draft"] = func(draft: Dictionary) -> void: entry["draft"] = draft
	GameSession.open_story_exercise(mode, config, solved)


static func _finish_periodic(state: Dictionary, task: String) -> void:
	var entry: Dictionary = _book(state)[task]
	var day := GameSession.day_number()
	entry["phase"] = "COOLDOWN"
	entry["completed_day"] = day
	entry["next_day"] = day + (5 if task == IRON_REPEAT else 3)
	entry.erase("draft")
	GameSession.state_changed.emit()


static func _book(state: Dictionary) -> Dictionary:
	if not state.has("day_work"):
		state["day_work"] = {}
	return state["day_work"]


static func _phase(state: Dictionary, task: String) -> String:
	if not _task_unlocked(state, task):
		return "LOCKED"
	var phase: String = state.get("day_work", {}).get(task, {}).get("phase", "LOCKED")
	return "OFFERED" if phase == "LOCKED" and task == CROP else phase


static func _task_unlocked(state: Dictionary, task: String) -> bool:
	var story: Dictionary = state["story"]
	if story["chapter"] < FIRST_CHAPTER.get(task, 5):
		# Older saves could already have received these requests during Chapter Two.
		return story["chapter"] == 2 and task in [FARM, STORAGE, MEAL] and state.get("day_work", {}).has(task)
	match task:
		CROP:
			return story["completed"].has("ST1-001")
		IRON:
			return story["completed"].has("ST2-001")
		IRON_REPEAT:
			return _phase(state, IRON) == "COMPLETED"
	return true


static func _store_effect(state: Dictionary, key: String, effect: String) -> void:
	var environment: Dictionary = state["environment"]
	if not environment.has("facility_effects"):
		environment["facility_effects"] = {}
	environment["facility_effects"][key] = effect


static func _action(title: String, start: Callable) -> Dictionary:
	return {"title": title, "started": start}


static func _choose_authored(id: StringName, facility: StringName, world: int, accepted: Callable) -> void:
	DialogueSystem.start(id, facility, world, {}, Callable(), true, {
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index == 0:
				accepted.call(),
	})


static func say(
	speaker: String, line: String, facility: StringName, world: int,
	finished := Callable(), options := {}, line_en := "",
) -> void:
	DialogueSystem.start_definition({
		"id": "world_conversation",
		"speaker_name": {"zh_CN": "旁白" if speaker == "主角" else speaker},
		"entry": "line",
		"blocks": {
			"line": {"lines": [{"zh_CN": line, "en": line_en, "speaker": "player" if speaker == "主角" else "npc"}]},
		},
	}, facility, world, finished, options)


static func offer(
	speaker: String, lines: Array, facility: StringName, world: int, label: String, accepted: Callable,
	speakers := {},
) -> void:
	var data := {
		"id": "local_offer",
		"speaker_name": {"zh_CN": speaker},
		"speakers": speakers,
		"entry": "offer",
		"blocks": {
			"offer": {"lines": lines, "choices": [
				{"zh_CN": label, "next": "close"},
				{"zh_CN": "稍后再说", "next": "close", "refusal": true},
			]},
			"close": {"lines": [{"zh_CN": "好。"}]},
		},
	}
	DialogueSystem.start_definition(data, facility, world, Callable(), {
		"finish_on_choice": true,
		"on_choice": func(index: int) -> void:
			if index == 0:
				accepted.call(),
	})
