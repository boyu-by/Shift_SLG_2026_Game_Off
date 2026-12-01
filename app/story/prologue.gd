extends RefCounted

const SURFACE := SceneRouter.World.SURFACE
const WAREHOUSE := &"warehouse"
const WORKSHOP := &"workshop"
const INSPECT := {
	"title": "传动机构",
	"case": "设备症状",
	"brief": "传动机构发生卡滞，检查磨损的部件。",
	"inspect": "齿轮的轮齿有磨损。这个型号需要查阅维修手册。",
	"action": "检查齿轮",
	"options": [],
	"accept_any": true,
}
const REPAIR := {
	"title": "传动齿轮检修",
	"case": "维修手册",
	"brief": "按手册核对传动机构的规格。",
	"inspect": "轴上有旧油污。磨损的零件由六角螺母固定，替换时需要同型号部件。",
	"action": "检修",
	"options": [
		{"id": "part", "label": "替换零件", "choices": ["传动齿轮", "密封垫圈", "轴承"]},
		{"id": "tool", "label": "维修工具", "choices": ["螺丝刀", "扳手", "锤子"]},
	],
	"correct": {"part": 0, "tool": 1},
}


static func location_for(stage: String) -> StringName:
	return WAREHOUSE if stage in ["manual", "compass", "arrival", "return"] else WORKSHOP


static func prompt(stage: String, facility: StringName) -> String:
	if location_for(stage) != facility:
		return ""
	match stage:
		"opening", "inspect":
			return "故障传动机构"
		"inspected":
			return "机修所仓库"
		"manual":
			return "翻查维修资料"
		"compass", "arrival":
			return "查看罗盘"
		"return":
			return "收好罗盘"
		"repair", "repaired":
			return "传动机构"
	return ""


static func open_interaction(story: Dictionary, facility: StringName) -> bool:
	var stage: String = story["stage"]
	if location_for(stage) != facility:
		return false
	var on_finish := Callable()
	match stage:
		"opening":
			on_finish = _continue.bind(story, "inspect", WORKSHOP)
		"inspect":
			return GameSession.open_story_exercise(&"repair", INSPECT, func(_selections: Dictionary) -> void:
				_continue(story, "inspected", WORKSHOP)
			)
		"inspected":
			on_finish = _continue.bind(story, "manual", WAREHOUSE)
		"manual":
			on_finish = _continue.bind(story, "compass", WAREHOUSE)
		"compass":
			on_finish = _switch_warehouse.bind(story, "arrival")
		"arrival":
			on_finish = _switch_warehouse.bind(story, "return")
		"return":
			on_finish = _continue.bind(story, "repair", WORKSHOP)
		"repair":
			var local: Dictionary = story["local"]["surface"]
			var config := REPAIR.duplicate(true)
			config["draft"] = local.get("tutorial_repair", {})
			config["on_draft"] = func(draft: Dictionary) -> void: local["tutorial_repair"] = draft
			return GameSession.open_story_exercise(&"repair", config, func(_selections: Dictionary) -> void:
				local.erase("tutorial_repair")
				_continue(story, "repaired", WORKSHOP)
			)
		"repaired":
			on_finish = _finish.bind(story)
		_:
			return false
	return DialogueSystem.start(StringName("v2_p_" + stage), facility, SceneRouter.current_world,
		{}, on_finish, false, {"allow_shift": false})


static func _continue(story: Dictionary, next: String, facility: StringName) -> void:
	story["stage"] = next
	if not SceneRouter.is_at_location(facility, SceneRouter.current_world):
		await SceneRouter.open_facility(facility)
	GameSession.state_changed.emit()
	open_interaction(story, facility)


static func _switch_warehouse(story: Dictionary, next: String) -> void:
	story["stage"] = next
	story["compass"] = "active"
	await SceneRouter.shift_facility(WAREHOUSE, SceneRouter.current_world, true)
	GameSession.state_changed.emit()
	open_interaction(story, WAREHOUSE)


static func _finish(story: Dictionary) -> void:
	await SceneRouter.return_to_map(SURFACE)
	story["chapter"] = 1
	story["stage"] = "escort"
	GameSession.record_story_node(&"T0-001")
	GameSession.story_checkpoint()
	DialogueSystem.start(&"v2_p_controls", &"hub", SURFACE, {}, GameSession.on_map_arrival, false, {
		"allow_shift": false, "on_cancel": GameSession.on_map_arrival,
	})
