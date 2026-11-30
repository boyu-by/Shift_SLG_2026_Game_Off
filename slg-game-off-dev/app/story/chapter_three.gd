extends RefCounted

const FIRST := &"ch3_01"
const REUNION := &"ch3_02"
const FINALE := &"ch3_08"
const COMPLETE := &"complete"
const ORDER := [FIRST, REUNION, &"ch3_03", &"ch3_04", &"ch3_05", &"ch3_06", &"ch3_07", FINALE, COMPLETE]
const TITLES := {
	FIRST: "飞空港的清晨",
	REUNION: "镜中人",
	&"ch3_03": "第二次相见",
	&"ch3_04": "不一样的回忆",
	&"ch3_05": "图书馆的客人",
	&"ch3_06": "重新认识",
	&"ch3_07": "明天见",
	FINALE: "站房的晚钟",
}
# The script skips several days between the later meetings.
const DAYS := {FIRST: 3, REUNION: 3, &"ch3_03": 4, &"ch3_04": 6, &"ch3_05": 9, &"ch3_06": 12, &"ch3_07": 12, FINALE: 12, COMPLETE: 12}


static func initial_state() -> Dictionary:
	return {
		"event": String(FIRST),
		"clock_played": false,
		"cursor": {},
		"observed": {"surface": {}, "inner": {}},
		"personal": {
			"surface": {"read_intro": false, "remembers": "lost_husband"},
			"inner": {"read_intro": false, "remembers": "lost_wife"},
		},
	}


static func is_valid(progress: Variant) -> bool:
	if not progress is Dictionary or not progress.get("event") is String:
		return false
	var event := StringName(progress["event"])
	if event not in ORDER or not progress.get("clock_played") is bool:
		return false
	if progress["clock_played"] != (event == COMPLETE) and event != FINALE:
		return false
	if not progress.get("cursor") is Dictionary or not progress.get("observed") is Dictionary:
		return false
	var personal: Variant = progress.get("personal")
	if not personal is Dictionary:
		return false
	var legacy_layout: bool = personal.get("surface") is Dictionary and personal["surface"].get("remembers") == "lost_wife"
	for world: String in ["surface", "inner"]:
		var character: Variant = personal.get(world)
		if not character is Dictionary or not character.get("read_intro") is bool:
			return false
		var remembers_wife := (world == "inner") != legacy_layout
		if character.get("remembers") != ("lost_wife" if remembers_wife else "lost_husband"):
			return false
		if event != FIRST and not character["read_intro"]:
			return false
		var observations: Variant = progress["observed"].get(world)
		if not observations is Dictionary:
			return false
		for id: Variant in observations:
			if not id is String or (StringName(id) not in TITLES and id != "ch3_08_after"):
				return false
			if not observations[id] is Array or observations[id].size() > 1025:
				return false
			for line: Variant in observations[id]:
				if not _valid_line_number(line):
					return false
	for key: Variant in progress["cursor"]:
		if key not in ["surface", "inner", "shared"] or not _valid_line_number(progress["cursor"][key]):
			return false
	return true


static func _valid_line_number(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 1024 and floor(value) == value


static func restore_progress(progress: Dictionary) -> void:
	if progress["personal"]["surface"]["remembers"] == "lost_wife":
		for key: String in ["personal", "cursor"]:
			var values: Dictionary = progress[key]
			var surface: Variant = values.get("surface")
			var inner: Variant = values.get("inner")
			values.erase("surface")
			values.erase("inner")
			if inner != null:
				values["surface"] = inner
			if surface != null:
				values["inner"] = surface
		# The station finale takes place in the surface world in both layouts.
		var observed: Dictionary = progress["observed"]
		var migrated := {"surface": {}, "inner": {}}
		for world: String in migrated:
			var other := "inner" if world == "surface" else "surface"
			for id: String in observed[world]:
				var target := world if id == String(FINALE) or id == "ch3_08_after" else other
				migrated[target][id] = observed[world][id]
		progress["observed"] = migrated
	var cursor: Dictionary = progress["cursor"]
	for key: String in cursor:
		cursor[key] = int(cursor[key])
	for world: String in ["surface", "inner"]:
		var observations: Dictionary = progress["observed"][world]
		for id: String in observations:
			var lines: Array = observations[id]
			for index in lines.size():
				lines[index] = int(lines[index])


static func intro_world(progress: Dictionary, preferred: String) -> String:
	if not progress["personal"][preferred]["read_intro"]:
		return preferred
	return "surface" if preferred == "inner" else "inner"


static func task_entries(progress: Dictionary, world: String) -> Array[Dictionary]:
	var event := StringName(progress["event"])
	var entries: Array[Dictionary] = []
	for step: StringName in ORDER:
		if step == COMPLETE:
			break
		var current := step == event
		var target := intro_world(progress, world) if step == FIRST and current else world
		var issuer := "图书管理员" if target == "inner" else "妇人"
		var summary := "去阿美希特图书馆，把借来的书还给管理员。" if target == "inner" else "去卡格维尔住宅，看看妇人的日常。"
		if step != FIRST:
			summary = "到%s查看镜面。" % ("阿美希特图书馆" if target == "inner" else "卡格维尔住宅")
		if step == FINALE:
			issuer = "机械姬"
			summary = "回卡格维尔空港站房门前，与机械姬交谈。"
		entries.append({
			"id": step,
			"title": TITLES[step],
			"issuer": issuer,
			"summary": summary,
			"group": ("event" if progress["cursor"].is_empty() else "active") if current else "settled",
			"required": true,
			"available": current,
		})
		if current:
			break
	return entries
