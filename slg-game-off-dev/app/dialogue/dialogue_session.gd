extends RefCounted

var speaker_name: String
var parallel_world_text: bool
var _portraits: Dictionary
var _speakers: Dictionary
var _blocks: Dictionary
var _block_id: String
var _line_index := 0


func _init(display_name: String, portraits: Dictionary, blocks: Dictionary, entry: String, speakers: Dictionary = {}, parallel := false) -> void:
	speaker_name = display_name
	parallel_world_text = parallel
	_portraits = portraits
	_speakers = speakers
	_blocks = blocks
	_block_id = entry


func portrait_for(world: int) -> Texture2D:
	return _portrait_for(world, _current_line()["speaker_id"])


func current_speaker_name() -> String:
	return _speaker_for(_current_line()["speaker_id"])


func previous_non_player_line(world: int) -> Dictionary:
	var lines: Array[Dictionary] = _blocks[_block_id]["lines"]
	for index in range(_line_index - 1, -1, -1):
		var line := lines[index]
		if not line["player"]:
			var speaker_id: String = line["speaker_id"]
			return {
				"speaker": _speaker_for(speaker_id),
				"portrait": _portrait_for(world, speaker_id),
				"text": line["text"],
			}
	return {}


func _portrait_for(world: int, speaker_id: String) -> Texture2D:
	var portraits: Dictionary = _portraits if speaker_id.is_empty() else _speakers[speaker_id]["portraits"]
	return portraits.get(world) as Texture2D


func _speaker_for(speaker_id: String) -> String:
	var display: String = speaker_name if speaker_id.is_empty() else _speakers[speaker_id]["name"]
	return "" if speaker_id == "narrator" or display.to_lower() in ["旁白", "narrator"] else display


func resume_at(previous: RefCounted) -> void:
	_block_id = previous.get("_block_id")
	seek_line(previous.call(&"current_line_index"))


func current_line_index() -> int:
	return _current_line()["source_index"]


func seek_line(index: int) -> void:
	var lines: Array[Dictionary] = _blocks[_block_id]["lines"]
	# The saved cursor is the authored position, even when a condition hides earlier lines.
	_line_index = lines.size() - 1
	for position in lines.size():
		if int(lines[position]["source_index"]) >= index:
			_line_index = position
			break


func current_text() -> String:
	return _current_line()["text"]


func is_player_line() -> bool:
	return _current_line()["player"]


func is_narration() -> bool:
	return not is_player_line() and current_speaker_name().is_empty()


func option_labels() -> Array[String]:
	var labels: Array[String] = []
	for choice in _choices():
		labels.append(choice["text"])
	return labels


func refusal_indices() -> Array[int]:
	var choices := _choices()
	var indices: Array[int] = []
	for index in choices.size():
		if choices[index].get("refusal", false):
			indices.append(index)
	return indices


func has_choices() -> bool:
	return not _choices().is_empty()


func has_next_line() -> bool:
	return _has_more_lines() or _blocks[_block_id]["next"] != ""


func advance() -> bool:
	if _has_more_lines():
		_line_index += 1
		return true

	var next: String = _blocks[_block_id]["next"]
	if next.is_empty():
		return false

	_enter_block(next)
	return true


func skip_to_choice_or_end() -> bool:
	var visited := {}
	while not visited.has(_block_id):
		visited[_block_id] = true
		var block: Dictionary = _blocks[_block_id]
		_line_index = block["lines"].size() - 1
		if has_choices():
			return true
		var next: String = block["next"]
		if next.is_empty():
			return false
		_enter_block(next)
	# Return control to the player if a chain loops without offering a choice.
	return true


func choose(index: int) -> void:
	var choices := _choices()
	if index >= 0 and index < choices.size():
		_enter_block(choices[index]["next"])


func _current_line() -> Dictionary:
	return _blocks[_block_id]["lines"][_line_index]


func _has_more_lines() -> bool:
	var lines: Array[Dictionary] = _blocks[_block_id]["lines"]
	return _line_index + 1 < lines.size()


func _choices() -> Array[Dictionary]:
	if _has_more_lines():
		return []
	return _blocks[_block_id]["choices"]


func _enter_block(block_id: String) -> void:
	_block_id = block_id
	_line_index = 0
