extends RefCounted

const DialogueSession := preload("res://app/dialogue/dialogue_session.gd")
const DATA_DIRECTORY := "res://data/dialogue"
const CHARACTER_DIRECTORY := "res://assets/art/characters/"
const WORLD_NAMES := {
	SceneRouter.World.SURFACE: "surface",
	SceneRouter.World.INNER: "inner",
}


static func load_session(dialogue_id: StringName, world: int, facts: Dictionary, locale: String) -> DialogueSession:
	var file_name := String(dialogue_id)
	if not file_name.is_valid_filename():
		push_error("Invalid dialogue ID: %s" % dialogue_id)
		return null

	var path := DATA_DIRECTORY.path_join(file_name + ".json")
	if not ResourceLoader.exists(path, "JSON"):
		push_error("Dialogue file not found: %s" % path)
		return null

	var resource := ResourceLoader.load(path, "JSON") as JSON
	if resource == null or not resource.data is Dictionary or resource.data.get("id") != file_name:
		push_error("%s must contain a dialogue object with matching id." % path)
		return null

	return create_session(resource.data, world, facts, locale)


static func create_session(definition: Dictionary, world: int, facts: Dictionary, locale: String) -> DialogueSession:
	var id := String(definition.get("id", "<unnamed>"))
	var blocks: Variant = definition.get("blocks")
	var entry: Variant = definition.get("entry")
	if not blocks is Dictionary or not entry is String or not blocks.has(entry):
		push_error("%s: entry must name an existing dialogue block." % id)
		return null
	if not WORLD_NAMES.has(world):
		push_error("%s: invalid world %s." % [id, world])
		return null

	var conditions := facts.duplicate()
	conditions["world"] = WORLD_NAMES[world]
	var english := TranslationServer.standardize_locale(locale).get_slice("_", 0) == "en"
	var speaker_text: Variant = definition.get("speaker_name")
	var speaker_name := _resolve_text(speaker_text, conditions, english, id + ".speaker_name")
	if speaker_name.is_empty():
		return null

	var identity := _resolve_text(speaker_text, conditions, false, id + ".speaker_name")
	var portraits: Variant = _load_portraits(definition.get("portraits", {}), identity, id, id)
	if portraits == null:
		return null
	var speakers: Variant = _prepare_speakers(definition.get("speakers", {}), conditions, english, id)
	if speakers == null:
		return null
	var parallel: Variant = definition.get("parallel_world_text", false)
	if not parallel is bool:
		push_error("%s.parallel_world_text must be a boolean." % id)
		return null

	var resolved_blocks := {}
	for block_id: String in blocks:
		var location := "%s.blocks.%s" % [id, block_id]
		var block := _prepare_block(blocks[block_id], blocks, conditions, english, location, speakers)
		if block.is_empty():
			return null
		resolved_blocks[block_id] = block
	return DialogueSession.new(speaker_name, portraits, resolved_blocks, entry, speakers, parallel)


static func _prepare_speakers(value: Variant, conditions: Dictionary, english: bool, id: String) -> Variant:
	if not value is Dictionary:
		push_error("%s.speakers must be an object." % id)
		return null
	var speakers := {}
	for key: String in value:
		var profile: Variant = value[key]
		var location := "%s.speakers.%s" % [id, key]
		if not profile is Dictionary:
			push_error("%s must be an object." % location)
			return null
		var display := _resolve_text(profile.get("name"), conditions, english, location + ".name")
		if display.is_empty():
			return null
		var identity := _resolve_text(profile.get("name"), conditions, false, location + ".name")
		var portraits: Variant = _load_portraits(profile.get("portraits", {}), identity, id, location)
		if portraits == null:
			return null
		speakers[key] = {"name": display, "portraits": portraits}
	return speakers


static func _prepare_block(block: Variant, blocks: Dictionary, conditions: Dictionary, english: bool, location: String, speakers: Dictionary) -> Dictionary:
	if not block is Dictionary:
		push_error("%s must be an object." % location)
		return {}

	var authored_lines: Variant = block.get("lines")
	var authored_choices: Variant = block.get("choices", [])
	var next: Variant = block.get("next", "")
	if not authored_lines is Array or authored_lines.is_empty() or not authored_choices is Array:
		push_error("%s requires a nonempty lines array and an optional choices array." % location)
		return {}
	if not next is String or (not next.is_empty() and (not blocks.has(next) or not authored_choices.is_empty())):
		push_error("%s.next must name an existing block and cannot coexist with choices." % location)
		return {}

	var lines: Array[Dictionary] = []
	for index in authored_lines.size():
		var line: Variant = authored_lines[index]
		var line_location := "%s.lines[%d]" % [location, index]
		var text := _resolve_text(line, conditions, english, line_location)
		if text.is_empty():
			return {}
		var speaker: Variant = line.get("speaker", "npc")
		if speaker not in ["npc", "player"]:
			push_error("%s.speaker must be npc or player." % line_location)
			return {}
		var speaker_id: Variant = line.get("speaker_id", "")
		if not speaker_id is String or (not speaker_id.is_empty() and not speakers.has(speaker_id)):
			push_error("%s.speaker_id must name an existing speaker." % line_location)
			return {}
		var required: Variant = line.get("when", {})
		if not required is Dictionary:
			push_error("%s.when must be an object of required facts." % line_location)
			return {}
		if _matches(required, conditions):
			lines.append({"text": text, "player": speaker == "player", "speaker_id": speaker_id, "source_index": index})
	if lines.is_empty():
		push_error("%s has no dialogue lines for the selected facts." % location)
		return {}

	var choices: Array[Dictionary] = []
	for index in authored_choices.size():
		var choice: Variant = authored_choices[index]
		var choice_location := "%s.choices[%d]" % [location, index]
		var text := _resolve_text(choice, conditions, english, choice_location)
		if text.is_empty():
			return {}
		var target: Variant = choice.get("next")
		if not target is String or target.is_empty() or not blocks.has(target):
			push_error("%s.next must name an existing block." % choice_location)
			return {}
		var refusal: Variant = choice.get("refusal", false)
		if not refusal is bool:
			push_error("%s.refusal must be a boolean." % choice_location)
			return {}
		choices.append({"text": text, "next": target, "refusal": refusal})
	return {"lines": lines, "choices": choices, "next": next}


static func _resolve_text(value: Variant, conditions: Dictionary, english: bool, location: String) -> String:
	if not _has_valid_text(value):
		push_error("%s requires nonempty zh_CN text and optional en text." % location)
		return ""

	var variants: Variant = value.get("variants", [])
	if not variants is Array:
		push_error("%s.variants must be an array." % location)
		return ""

	var selected: Dictionary = value
	var matched := false
	for index in variants.size():
		var variant: Variant = variants[index]
		if not _has_valid_text(variant):
			push_error("%s.variants[%d] requires localized text." % [location, index])
			return ""
		var when: Variant = variant.get("when")
		if not when is Dictionary or when.is_empty():
			push_error("%s.variants[%d].when must be a nonempty object." % [location, index])
			return ""
		if not matched and _matches(when, conditions):
			selected = variant
			matched = true

	var chinese: String = selected["zh_CN"]
	if not english:
		return chinese
	var translated: String = selected.get("en", "")
	return translated if not translated.strip_edges().is_empty() else String(TranslationServer.translate(chinese))


static func _has_valid_text(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var chinese: Variant = value.get("zh_CN")
	return chinese is String and not chinese.strip_edges().is_empty() and value.get("en", "") is String


static func _matches(required: Dictionary, conditions: Dictionary) -> bool:
	for key in required:
		if not conditions.has(key) or conditions[key] != required[key]:
			return false
	return true


static func _load_portraits(paths: Variant, identity: String, id: String, location: String) -> Variant:
	if not paths is Dictionary:
		push_error("%s.portraits must be an object keyed by world." % location)
		return null

	var portraits := {}
	for world in WORLD_NAMES:
		var world_name: String = WORLD_NAMES[world]
		var authored: Variant = paths.get(world_name, "")
		if not authored is String or (paths.has(world_name) and not authored.begins_with("res://")):
			push_error("%s.portraits.%s must point to a project texture." % [location, world_name])
			return null
		var character := _portrait_character(identity, id, world, authored.get_file())
		if character.is_empty():
			continue
		var path := CHARACTER_DIRECTORY + character + ".png"
		# For other named roles, direct references to updated assets can override the role default.
		if (
			not _is_assistant(identity)
			and authored.begins_with(CHARACTER_DIRECTORY)
			and authored.get_file().begins_with("chapter")
		):
			path = authored
		var portrait := ResourceLoader.load(path, "Texture2D") as Texture2D
		if portrait == null:
			push_error("%s.portraits.%s could not load a texture: %s" % [location, world_name, path])
			return null
		portraits[world] = portrait
	return portraits


static func _is_assistant(identity: String) -> bool:
	return identity in ["机械姬", "机械姬（人造人）", "炼金人偶", "助手"]


static func _portrait_character(identity: String, id: String, world: int, former_art: String) -> String:
	if _is_assistant(identity):
		# The assistants are still separate during the compass sacrifice in scene 06.
		if id.begins_with("v2_4_07_") or id.begins_with("v2_4_09_"):
			return "chapter4_assitant"
		if (
			identity in ["机械姬（人造人）", "炼金人偶"]
			or former_art in ["mechanical_inner_portrait.png", "mechanical_inner_cloak_portrait.png"]
		):
			return "chapter2_inner_assitant"
		if former_art in ["mechanical_surface_portrait.png", "mechanical_living_portrait.png"]:
			return "chapter2_surface_assitant"
		return "chapter2_inner_assitant" if world == SceneRouter.World.INNER else "chapter2_surface_assitant"

	match identity:
		"旁白", "工作台", "药剂配方":
			return ""
		"警察":
			return "chapter1_inner_police" if former_art == "detective_portrait.png" else "chapter1_surface_police"
		"侦探":
			return "chapter1_inner_police"
		"差分机操作员":
			return "chapter1_inner_operator" if former_art == "apprentice_portrait.png" else "chapter1_surface_operator"
		"术式学徒":
			return "chapter1_inner_operator"
		"妇人", "妻子":
			return "chapter3_surface_wife"
		"图书馆管理员", "图书管理员", "丈夫":
			return "chapter3_inner_husband"
		_:
			return "npc_female"
