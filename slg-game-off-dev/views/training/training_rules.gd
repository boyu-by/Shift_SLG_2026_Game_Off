extends RefCounted

const SPECTRUM_MIN := Vector2(0.08, 0.16)
const SPECTRUM_MAX := Vector2(0.44, 0.56)
const RUNES := 4
const RITUAL_SLOTS := 8
const LEGACY_RITUAL_MASK := 0b01010101
const RITUAL_PERIOD := 5.2
const RITUAL_LEAD := 0.125
const RITUAL_WINDOW := 0.061
const GUIDING_SPELL := "止风术"
const REINFORCEMENT_SPELL := "加固术式"
# Saved ritual drafts record the index in this list.
const SPELLS := [GUIDING_SPELL, "催长术", "安眠术", "放晴术", "甘霖术", REINFORCEMENT_SPELL]
const SPELL_DESCRIPTIONS := {
	GUIDING_SPELL: "引导紊乱的气流改道，减弱航线和设备周围的强风。",
	"催长术": "激发植物的生机，促进植物萌发和生长。",
	"安眠术": "安抚附近躁动的生物，帮助它们安静入睡。",
	"放晴术": "驱散阴云和湿气，让周围恢复晴朗、干燥。",
	"甘霖术": "在缺水区域降下温和的雨，为土壤和作物补水。",
	REINFORCEMENT_SPELL: "固定便携镜框的术式连接，让镜子在移动时仍能映出另一侧。",
}
const REPAIR_MISMATCH := {
	"part": "零件与故障不符。请对照观察记录，更换零件。",
	"tool": "工具与固定方式不符。请对照观察记录，更换工具。",
}

const LESSONS := {
	&"repair": {
		"title": "通风机检修",
		"case": "设备症状",
		"brief": "通风机停转。先观察风机，再选择替换件与工具。",
		"inspect": "扇叶有一道凹痕，转起来会撞击外壳。扇叶由六角螺母固定。",
		"action": "检修",
		"options": [
			{"id": "part", "label": "替换零件", "choices": ["新扇叶", "齿轮", "垫圈"]},
			{"id": "tool", "label": "维修工具", "choices": ["开口扳手", "木槌", "起子"]},
		],
	},
	&"meal": {
		"title": "餐馆上菜",
		"case": "船员的要求",
		"brief": "“船上颠了一路，胃里难受得很。有没有什么热乎又清淡的东西？”",
		"action": "上菜",
		"options": [
			{"id": "dish", "label": "主菜", "choices": ["清炖热汤", "炙烤", "凉拌", "热汤面"]},
			{"id": "seasoning", "label": "佐料", "choices": ["海盐", "辣油", "香醋", "不加佐料"]},
		],
	},
	&"ritual": {
		"title": "术式练习",
		"case": "符文法阵",
		"brief": "跟随光标的节奏。光标靠近亮起的符文时引导魔力。",
		"action": "启动法阵",
		"options": [
			{"id": "spell", "label": "术式", "choices": SPELLS},
		],
	},
	&"alchemy": {
		"title": "调和异常植物",
		"case": "样本与光谱",
		"brief": "叶片沾满铁锈。搭配材料，观察光谱的变化。",
		"action": "炼成",
		"options": [
			{"id": "base", "label": "基底药材", "choices": ["雾铃花", "安神草", "雾露草"]},
			{"id": "sample", "label": "表之质", "choices": ["不添加", "黑水样本", "星莓样本"]},
			{"id": "catalyst", "label": "调和辅料", "choices": ["苦胆汁", "月伞菇", "霜棱晶"]},
		],
	},
}

const MATERIAL_EFFECTS := {
	"base": [Vector2(0.14, 0.45), Vector2(0.42, 0.30), Vector2(-0.28, -0.12)],
	"sample": [Vector2.ZERO, Vector2(0.36, -0.28), Vector2(0.15, -0.40)],
	"catalyst": [Vector2(-0.10, 0.17), Vector2(-0.28, 0.32), Vector2(0.15, -0.13)],
}


static func random_ritual_mask() -> int:
	var slots := range(RITUAL_SLOTS)
	slots.shuffle()
	var mask := 0
	for index in RUNES:
		mask |= 1 << slots[index]
	return mask


static func ritual_slots(mask: int) -> Array[int]:
	var slots: Array[int] = []
	for slot in RITUAL_SLOTS:
		if mask & (1 << slot):
			slots.append(slot)
	return slots


static func suggested_draft(exercise: StringName, draft: Dictionary, lesson: Dictionary) -> Dictionary:
	if lesson.get("accept_any", false):
		return {}
	return _find_solution(exercise, lesson, lesson["options"], draft, 0)


static func _find_solution(exercise: StringName, lesson: Dictionary, rows: Array, draft: Dictionary, index: int) -> Dictionary:
	if index == rows.size():
		return draft if evaluate(exercise, draft, lesson).is_empty() else {}
	var row: Dictionary = rows[index]
	var field: String = row["id"]
	var choices := range(row["choices"].size())
	var current: int = draft.get(field, -1)
	if current in choices:
		choices.erase(current)
		choices.push_front(current)
	for choice: int in choices:
		var candidate := draft.duplicate()
		candidate[field] = choice
		var result := _find_solution(exercise, lesson, rows, candidate, index + 1)
		if not result.is_empty():
			return result
	return {}


static func spectrum(draft: Dictionary, lesson: Dictionary = {}) -> Vector2:
	var effects: Dictionary = lesson.get("material_effects", MATERIAL_EFFECTS)
	var point := Vector2.ZERO
	for kind: String in effects:
		if draft.has(kind):
			point += effects[kind][draft[kind]]
	return point


static func spectrum_offset(point: Vector2) -> Vector2i:
	return Vector2i((point - point.clamp(SPECTRUM_MIN, SPECTRUM_MAX)).sign())


static func spectrum_feedback(draft: Dictionary, lesson: Dictionary) -> String:
	var offset := spectrum_offset(spectrum(draft, lesson))
	var directions: PackedStringArray = []
	if offset.x != 0:
		directions.append(TranslationServer.translate("活性偏低") if offset.x < 0 else TranslationServer.translate("活性偏高"))
	if offset.y != 0:
		directions.append(TranslationServer.translate("调和度偏低") if offset.y < 0 else TranslationServer.translate("调和度偏高"))
	if directions.is_empty():
		return ""
	return TranslationServer.translate("%s。\n换一种材料后再检查光谱。") % String(TranslationServer.translate("、")).join(directions)


static func evaluate(exercise: StringName, draft: Dictionary, lesson: Dictionary = {}) -> String:
	if lesson.get("accept_any", false):
		return ""
	var spell_key: String = lesson.get("spell_key", "")
	if exercise == &"ritual" and not spell_key.is_empty() and draft.get("spell", -1) != SPELLS.find(spell_key):
		return "这组术式没有稳住镜框。可以换一种术式再试。"
	var correct: Dictionary = lesson.get("correct", {})
	if not correct.is_empty():
		for field: String in correct:
			if draft.get(field, -1) != correct[field]:
				var default_feedback := "效果与委托要求不同。可以调整后重试。"
				if exercise == &"repair":
					default_feedback = REPAIR_MISMATCH.get(field, default_feedback)
				return lesson.get("wrong_" + field, lesson.get("wrong", default_feedback))
		if exercise != &"alchemy":
			return ""
	match exercise:
		&"repair":
			if draft["part"] == 1:
				return "齿轮咬合正常，但风机仍有撞击声，扇叶边缘的凹痕还在。"
			if draft["part"] == 2:
				return "垫圈装稳了，扇叶每转一圈仍会刮到外壳。"
			if draft["tool"] == 1:
				return "敲击后机壳发出闷响，固定扇叶的六角螺母没有松动。"
			if draft["tool"] == 2:
				return "起子拧不开固定扇叶的六角螺母，变形的扇叶仍然卡在原处。"
		&"meal":
			if draft["dish"] == 1:
				return "船员：这肉倒是热的，可有些油腻。能来点清淡的吗？"
			if draft["dish"] == 2:
				return "船员：这碗太凉了。我的胃不太舒服，想吃点热的。"
			if draft["seasoning"] not in [0, 3]:
				return "船员：汤是热的，可这个味道太重了。清淡一些就好。"
		&"alchemy":
			return spectrum_feedback(draft, lesson)
	return ""
