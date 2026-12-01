extends RefCounted

const TITLES := {
	&"T0-001": "一项普通的维修工作",
	&"ST1-001": "了解研究者",
	&"ST2-001": "陌生的感知",
	&"EV2-001": "镜中一瞥",
	&"ST3-001": "一杯茶",
	&"ST3-002": "镜子另一端的声音",
	&"M3-001": "让镜子随身携带",
	&"M3-001-confirmation": "确认两侧镜框",
	&"ST3-003": "一次偶然的探访",
	&"EV3-001": "晚钟",
	&"ST4-001": "拯救世界",
}


static func entries(state: Dictionary, world: int) -> Array[Dictionary]:
	var story: Dictionary = state["story"]
	var task := _current_objective(state, world)
	if task.is_empty() or story["completed"].has(String(task["id"])):
		return []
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
			return _entry(&"T0-001", "inspect", "在机修所检查传动机构，找出故障。", &"workshop")
		"0:inspected", "0:manual":
			return _entry(&"T0-001", "warehouse", "前往维修所仓库查找传动机构的维修手册。", &"warehouse")
		"0:compass", "0:arrival":
			return _entry(&"T0-001", "warehouse", "在仓库查看罗盘的异动。", &"warehouse")
		"0:return":
			return _entry(&"T0-001", "repair", "在仓库收好罗盘，再回机修所继续检修。", &"warehouse")
		"0:repair", "0:repaired":
			return _entry(&"T0-001", "repair", "在机修所按手册修好传动齿轮并结束检修。", &"workshop")
		"1:escort":
			var people := "侦探和术式学徒" if inner else "警察和差分机操作员"
			return _entry(&"ST1-001", "escort", "到%s与%s交谈，查看研究记录并看完押送经过。" % [restaurant, people], SceneRouter.RESTAURANT)
		"2:briefing":
			return _entry(&"ST2-001", "briefing", "前往%s，查看早间异常报告。" % station, SceneRouter.STATION)
		"2:work":
			var world_key := "inner" if inner else "surface"
			var local: Dictionary = state.get("early", {}).get(world_key, {})
			if not local.get("briefed", false) and not local.get("work_intro", false):
				return _entry(&"ST2-001", "work", "先前往%s查看这里的早间异常报告。" % station, SceneRouter.STATION)
			var summary := "到炼金工坊完成法阵维护。" if inner else "到机修所检查蒸汽设备并完成检修。"
			return _entry(&"ST2-001", "work", summary, &"workshop")
		"2:followup":
			return _entry(&"ST2-001", "followup", "到%s与%s谈谈刚才的异常。" % [restaurant, assistant], SceneRouter.RESTAURANT)
		"2:glimpse":
			return _entry(&"EV2-001", "glimpse", "返回主地图，继续观看镜中一瞥和后续演出。", &"map")
		"3:tea":
			return _entry(&"ST3-001", "tea", "到%s和%s喝茶，聊聊近来的变化。" % [restaurant, assistant], SceneRouter.RESTAURANT)
		"3:mirror":
			return _entry(&"ST3-002", "mirror", "前往%s，听完镜子两端的对话。" % mirror, &"mirror")
		"3:work":
			var summary := "到炼金工坊调整固定镜框的术式。" if inner else "到机修所修好镜框支架和固定扣。"
			return _entry(&"M3-001", "work", summary, &"workshop")
		"3:portable":
			return _entry(&"M3-001-confirmation", "portable", "回%s，在镜前确认两侧的镜框都能随身携带。" % mirror, &"mirror")
		"3:visit":
			return _entry(&"ST3-003", "visit", "到%s探访，看看昨天修好的镜框用得怎么样。" % mirror, &"mirror")
		"3:bell":
			return _entry(&"EV3-001", "bell", "返回主地图，听完晚钟演出。", &"map")
		"4:street":
			return _entry(&"ST4-001", "street", "在主地图听取钟楼异变的消息。", &"map")
		"4:plaza":
			return _entry(&"ST4-001", "tower", "前往钟楼广场，与前来帮忙的两人会合。", SceneRouter.TOWER)
		"4:interior":
			return _entry(&"ST4-001", "tower", "进入钟楼，了解研究者发现的异变。", SceneRouter.TOWER)
		"4:couple":
			return _entry(&"ST4-001", "tower", "在钟楼广场查看便携镜，听完镜中的对话。", SceneRouter.TOWER)
		"4:core":
			return _entry(&"ST4-001", "tower", "在钟楼内查看核心，了解融合方案。", SceneRouter.TOWER)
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
