extends Node

# 每项的第二个值是音量（dB），数值越接近 0 dB 声音越响。共用同一项的触发场景会一起调整。
const CUES := {
	&"text": ["res://assets/audio/sfx/text.ogg", -20.0], # 人物对白逐字出现、仪式符文命中
	&"narration": ["res://assets/audio/sfx/text.ogg", -27.0], # 旁白逐字出现
	&"reply": ["res://assets/audio/sfx/reply.ogg", -20.0], # 主角回复气泡出现
	&"click": ["res://assets/audio/sfx/click.ogg", -19.0], # 通用点击、继续对话、部分训练操作
	&"confirm": ["res://assets/audio/sfx/confirm.ogg", -16.0], # 菜单或对话选项确认
	&"back_to_map": ["res://assets/audio/sfx/back_to_map.ogg", -19.0], # 设施内的「返回地图」收尾声
	&"error": ["res://assets/audio/sfx/error.ogg", -16.0], # 训练警告或操作失误
	&"page": ["res://assets/audio/sfx/page.ogg", -17.0], # 对话记录、任务面板、进入图书馆
	&"flip": ["res://assets/audio/sfx/flip.ogg", -17.0], # 表里世界切换、进入里世界工坊、工坊异常、启动仪式
	&"air": ["res://assets/audio/sfx/air.ogg", -29.0], # 表世界工坊异常时的气流声
	&"workshop": ["res://assets/audio/sfx/workshop.ogg", -18.0], # 进入表世界工坊的金属声
	&"tower": ["res://assets/audio/sfx/tower.ogg", -18.0], # 进入表里世界钟楼的开锁声
	&"restaurant": ["res://assets/audio/sfx/restaurant.ogg", -20.0], # 进入表世界食堂、配餐完成
	&"glass": ["res://assets/audio/sfx/glass.ogg", -20.0], # 进入里世界魔药房、炼药操作和完成
	&"wood": ["res://assets/audio/sfx/wood.ogg", -18.0], # 进入表世界住宅的木门声
	&"warehouse": ["res://assets/audio/sfx/warehouse.ogg", -18.0], # 进入仓库的开门声
	&"metal": ["res://assets/audio/sfx/metal.ogg", -19.0], # 修理操作和保险丝剧情的金属声
	&"repair_complete": ["res://assets/audio/sfx/repair_complete.ogg", -17.0], # 维修训练完成的机械扣合声
	&"ritual_complete": ["res://assets/audio/sfx/ritual_complete.ogg", -20.0], # 术式训练完成的短铃声
	&"surface_facility_focus": ["res://assets/audio/sfx/metal.ogg", -20.0], # 表世界主地图建筑选中
	&"inner_facility_focus": ["res://assets/audio/sfx/glass.ogg", -10.0], # 里世界主地图建筑选中
}

# 曲目文件名与音量（dB）。场景共用同一曲目时会接着播放。
const MUSIC := {
	&"home": -11.0, # 标题界面
	&"surface_map": -13.0, # 表世界地图和车站
	&"inner_map": -15.0, # 里世界地图和车站
	&"restaurant": -15.0, # 表世界食堂
	&"surface_workshop": -25.0, # 表世界工坊
	&"inner_crafting": -14.0, # 里世界工坊和魔药房
	&"clock_tower": -13.0, # 表里世界钟楼和仓库
	&"mirror_rooms": -12.0, # 住宅和图书馆
	&"fusion": -16.0, # 融合剧情
	&"ending": -17.0, # 结局
}
const MUSIC_FADE_SECONDS := 0.55
const MUSIC_INTRO_OFFSETS := {
	&"inner_crafting": 0.90,
	&"clock_tower": 0.50,
}
const FACILITY_FOCUS_INTERVAL_MSEC := 100

var _music_player: AudioStreamPlayer
var _fading_music_player: AudioStreamPlayer
var _music_fade: Tween
var _room_tone: AudioStreamPlayer
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _last_text_msec := -100
var _last_facility_focus_msec := -FACILITY_FOCUS_INTERVAL_MSEC


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)
	_fading_music_player = AudioStreamPlayer.new()
	add_child(_fading_music_player)
	_room_tone = AudioStreamPlayer.new()
	_room_tone.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_room_tone)


func _exit_tree() -> void:
	if _music_fade != null:
		_music_fade.kill()
	_stop_music(_music_player)
	_stop_music(_fading_music_player)
	for player in _players.values():
		player.stop()
		player.stream = null
	_room_tone.stop()
	_room_tone.stream = null


func play(cue: StringName, pitch := 1.0) -> void:
	var sound: Array = CUES.get(cue, [])
	if sound.is_empty():
		push_warning("Unknown audio cue: %s" % cue)
		return
	var player := _players.get(cue) as AudioStreamPlayer
	if player == null:
		var stream := load(sound[0]) as AudioStream
		if stream == null:
			return
		player = AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = sound[1]
		add_child(player)
		_players[cue] = player
	player.pitch_scale = pitch
	player.play()


func typewriter(narration: bool) -> void:
	var now := Time.get_ticks_msec()
	var interval := 125 if narration else 75
	if now - _last_text_msec >= interval:
		_last_text_msec = now
		play(&"narration" if narration else &"text", 0.82 if narration else 1.0)


func focus_facility(inner: bool) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_facility_focus_msec < FACILITY_FOCUS_INTERVAL_MSEC:
		return
	_last_facility_focus_msec = now
	if inner:
		play(&"inner_facility_focus", 1.18)
	else:
		play(&"surface_facility_focus", 0.95)


func enter_facility(facility: StringName, inner: bool, just_flipped := false) -> void:
	match facility:
		&"workshop":
			if not inner:
				play(&"workshop")
			elif not just_flipped:
				play(&"flip", 1.25)
		&"tower":
			play(&"tower", 0.85 if inner else 1.0)
		&"restaurant":
			play(&"glass" if inner else &"restaurant")
		&"mirror":
			play(&"page" if inner else &"wood")
		&"warehouse":
			play(&"warehouse")


func update_music(scene_path: String, inner: bool) -> void:
	var track := _music_track(scene_path, inner)
	var path := "" if track.is_empty() else "res://assets/audio/bgm/%s.ogg" % track
	var current := _music_player.stream.resource_path if _music_player.stream else ""
	if path == current:
		return

	var incoming := _fading_music_player
	var resume_fading := not path.is_empty() and incoming.playing and incoming.stream.resource_path == path
	var start_at: float = MUSIC_INTRO_OFFSETS.get(track, 0.0)
	var stream: AudioStreamOggVorbis
	if resume_fading:
		stream = incoming.stream as AudioStreamOggVorbis
	elif not path.is_empty():
		stream = load(path) as AudioStreamOggVorbis
		if stream == null:
			return
		stream.loop = track != &"ending"
		stream.loop_offset = start_at

	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	if not resume_fading:
		_stop_music(incoming)
	var outgoing := _music_player
	_music_player = incoming
	_fading_music_player = outgoing

	if not outgoing.playing and stream == null:
		_stop_music(outgoing)
		return
	_music_fade = create_tween().set_parallel(true)
	if outgoing.playing:
		_music_fade.tween_property(outgoing, "volume_linear", 0.0, MUSIC_FADE_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	else:
		_stop_music(outgoing)
	if stream != null:
		if not resume_fading:
			incoming.stream = stream
			incoming.volume_linear = 0.0
			incoming.play(start_at)
		_music_fade.tween_property(incoming, "volume_linear", db_to_linear(MUSIC[track]), MUSIC_FADE_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_music_fade.finished.connect(_finish_music_fade.bind(outgoing))


func _finish_music_fade(outgoing: AudioStreamPlayer) -> void:
	_stop_music(outgoing)
	_music_fade = null


func _stop_music(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null


func _music_track(scene_path: String, inner: bool) -> StringName:
	match scene_path.get_file():
		"home_menu.tscn":
			return &"home"
		"main.tscn":
			return &"inner_map" if inner else &"surface_map"
		"surface_restaurant.tscn":
			return &"restaurant"
		"surface_workshop.tscn":
			return &"surface_workshop"
		"inner_workshop.tscn", "inner_potion_room.tscn":
			return &"inner_crafting"
		"surface_tower.tscn", "inner_tower.tscn", "warehouse.tscn":
			return &"clock_tower"
		"residence.tscn", "library.tscn":
			return &"mirror_rooms"
		"fusion.tscn":
			return &"fusion"
		"chapter_ending.tscn":
			return &"ending"
	return &""


func update_room_tone(scene_path: String, tower_outdoors := false) -> void:
	var stream: AudioStreamWAV
	var volume_db := -28.0 # 工坊锅炉
	match scene_path.get_file():
		"surface_workshop.tscn":
			stream = load("res://assets/audio/sfx/boiler.wav") as AudioStreamWAV
		"surface_tower.tscn", "inner_tower.tscn":
			if not tower_outdoors:
				stream = load("res://assets/audio/sfx/clock.wav") as AudioStreamWAV
				volume_db = 0.0 # 滴答素材本身的响度较低
	if _room_tone.stream == stream:
		return
	_room_tone.stop()
	_room_tone.stream = stream
	if stream != null:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		_room_tone.volume_db = volume_db
		_room_tone.play()
