extends RefCounted

const TITLES := {
	&"T0-001": "一项普通的维修工作",
	&"ST1-001": "了解研究员",
	&"ST2-001": "陌生的感知",
	&"M2-001": "蒸汽设备故障检修",
	&"ST3-001": "一杯茶",
	&"ST3-002": "镜子另一端的声音",
	&"M3-001": "便携镜框支架检修",
	&"ST3-003": "一次偶然的探访",
	&"EV3-001": "晚钟",
	&"ST4-001": "拯救世界",
}


static func entries(state: Dictionary, world: int) -> Array[Dictionary]:
	var story: Dictionary = state["story"]
	var task := _current_objective(state, world)
	if task.is_empty():
		return []
	# Repair is recorded before the mirror confirmation. Keep its task visible through that scene.
	var confirming_mirror: bool = task["id"] == &"M3-001" and story["stage"] == "portable"
	if story["completed"].has(String(task["id"])) and not confirming_mirror:
		return []
	if world == SceneRouter.World.INNER:
		match task["id"]:
			&"M2-001":
				task["title"] = "异常术式维护"
			&"M3-001":
				task["title"] = "镜框术式维护"
	if not task.has("destination_world"):
		task["destination_world"] = world
	return [task]


static func _current_objective(state: Dictionary, world: int) -> Dictionary:
	var story: Dictionary = state["story"]
	var phase := "%d:%s" % [story["chapter"], story["stage"]]
	var inner := world == SceneRouter.World.INNER
	var station := "驿站" if inner else "空港站房"
	var restaurant := "魔药房" if inner else "餐馆"
	var mirror := "图书馆" if inner else "住宅"
	var assistant := "炼金人偶" if inner else "机械姬"
	match phase:
		"0:opening", "0:inspect":
			return _entry(&"T0-001", "inspect", "检查机修所的传动机构。先观察设备，再检查故障部件。", &"workshop")
		"0:inspected":
			return _entry(&"T0-001", "leave_workshop", "查看机修所里的仓库入口，跟随提示去拿维修手册。", &"workshop")
		"0:manual":
			return _entry(&"T0-001", "manual", "在机修所仓库翻查传动机构的维修资料。", &"warehouse")
		"0:compass":
			return _entry(&"T0-001", "compass", "查看仓库里发出异动的罗盘。", &"warehouse")
		"0:arrival":
			return _entry(&"T0-001", "arrival", "再次查看罗盘，弄清刚才发生了什么。", &"warehouse")
		"0:return":
			return _entry(&"T0-001", "return", "在仓库收好罗盘，再回机修所继续检修。", &"warehouse")
		"0:repair":
			return _entry(&"T0-001", "repair", "在机修所按手册修好传动齿轮并结束检修。", &"workshop")
		"0:repaired":
			return _entry(&"T0-001", "repaired", "检查修好的传动机构，结束这次检修。", &"workshop")
		"1:escort":
			var people := "侦探和术式学徒" if inner else "警察和差分机操作员"
			if not inner:
				var surface: Dictionary = state.get("early", {}).get("surface", {})
				match surface.get("escort_step", ""):
					"offer":
						return _entry(&"ST1-001", "escort", "继续和警察交谈。可准备午餐，也可直接查看押送经过。", SceneRouter.RESTAURANT)
					"served", "escort":
						return _entry(&"ST1-001", "escort", "回到餐馆，继续查看研究记录和押送经过。", SceneRouter.RESTAURANT)
			return _entry(&"ST1-001", "escort", "到%s与%s交谈，查看研究记录并看完押送经过。" % [restaurant, people], SceneRouter.RESTAURANT)
		"2:briefing":
			return _entry(&"ST2-001", "briefing", "前往%s，查看早间异常报告。" % station, SceneRouter.STATION)
		"2:work":
			var world_key := "inner" if inner else "surface"
			var local: Dictionary = state.get("early", {}).get(world_key, {})
			if not local.get("briefed", false) and not local.get("work_intro", false):
				return _entry(&"ST2-001", "work", "先在%s查看本世界的早间异常报告，再去工作台。" % station, SceneRouter.STATION)
			var summary := "到炼金工坊检查法阵。读完异常提示后，继续完成维护。" if inner else "到机修所检查蒸汽设备。读完异常提示后，继续完成检修。"
			if local.get("work_interrupted", false):
				summary = "回炼金工坊继续维护法阵。术式选择和符文进度会保留。" if inner else "回机修所继续检修蒸汽设备。零件和工具选择会保留。"
			return _entry(&"M2-001", "work", summary, &"workshop")
		"2:followup":
			return _entry(&"ST2-001", "followup", "到%s与%s谈谈刚才的异常。" % [restaurant, assistant], SceneRouter.RESTAURANT)
		"3:tea":
			return _entry(&"ST3-001", "tea", "到%s和%s喝茶，聊聊近来的变化。" % [restaurant, assistant], SceneRouter.RESTAURANT)
		"3:mirror":
			return _entry(&"ST3-002", "mirror", "前往%s，听完镜子两端的对话。" % mirror, &"mirror")
		"3:work":
			var summary := "到炼金工坊用加固术式稳住镜框。" if inner else "到机修所修好镜框支架和固定扣。两处故障都要检修。"
			return _entry(&"M3-001", "work", summary, &"workshop")
		"3:portable":
			return _entry(&"M3-001", "portable", "回%s，在镜前确认两侧的镜框都能随身携带。" % mirror, &"mirror")
		"3:visit":
			return _entry(&"ST3-003", "visit", "到%s探访，看看昨天修好的镜框用得怎么样。" % mirror, &"mirror")
		"3:bell":
			return _entry(&"EV3-001", "bell", "返回主地图，听完晚钟演出。", &"map")
		"4:street":
			return _entry(&"ST4-001", "street", "在主地图听取钟楼异变的消息。", &"map")
		"4:plaza":
			return _entry(&"ST4-001", "plaza", "前往钟楼广场，与前来帮忙的两人会合。", SceneRouter.TOWER)
		"4:interior":
			return _entry(&"ST4-001", "interior", "登上钟楼，了解研究员发现的异变。", SceneRouter.TOWER)
		"4:couple":
			return _entry(&"ST4-001", "couple", "在钟楼广场查看便携镜，听完镜中的对话。", SceneRouter.TOWER)
		"4:core":
			return _entry(&"ST4-001", "core", "在钟楼内查看核心，了解融合方案。", SceneRouter.TOWER)
		"4:confirm":
			return _entry(&"ST4-001", "compass", "在钟楼核心确认是否放入罗盘。", SceneRouter.TOWER)
		"4:sacrifice":
			return _entry(&"ST4-001", "compass", "在钟楼核心完成罗盘献祭。", SceneRouter.TOWER)
		"4:fusion_07", "4:fusion_08", "4:fusion_09":
			return _entry(&"ST4-001", "fusion", "继续观看融合演出，直到结局。", &"fusion")
	return {}


static func _entry(id: StringName, step: String, summary: String, destination: StringName) -> Dictionary:
	return {
		"id": id,
		"title": TITLES[id],
		"summary": summary,
		"destination": destination,
		"required": true,
		"status": "进行中",
		"notification_key": "%s:%s" % [id, step],
	}
