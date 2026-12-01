extends Node

signal world_changed(world: int)

enum World { SURFACE, INNER }
enum Motion { IMMEDIATE, SHIFT, TRAVEL }

const MAP_SCENE := "res://app/main.tscn"
const HOME_SCENE := "res://views/menus/home_menu.tscn"
const CHAPTER_ENDING_SCENE := "res://views/menus/chapter_ending.tscn"
const WAREHOUSE_SCENE := "res://views/story/warehouse.tscn"
const FUSION_SCENE := "res://views/story/fusion.tscn"
const WORLD_TRANSITION := preload("res://views/transitions/world_transition.tscn")
const DEFAULT_MAP_VIEW := Vector3(0, 0, 1)
const STATION := &"hub"
const TOWER := &"tower"
const RESTAURANT := &"restaurant"
const LOCATION_NAMES := {
	&"map": ["主地图", "主地图"],
	STATION: ["空港站房", "驿站"],
	TOWER: ["钟楼", "钟楼"],
	RESTAURANT: ["餐厅", "酒馆与炼药房"],
	&"workshop": ["机修所", "术式工坊"],
	&"mirror": ["住宅", "图书馆"],
	&"warehouse": ["维修所仓库", "维修所仓库"],
	&"fusion": ["融合演出", "融合演出"],
}
const FACILITY_SCENES := {
	&"warehouse": {World.SURFACE: WAREHOUSE_SCENE, World.INNER: WAREHOUSE_SCENE},
	&"mirror": {
		World.SURFACE: "res://views/facilities/mirror/residence.tscn",
		World.INNER: "res://views/facilities/mirror/library.tscn",
	},
	TOWER: {
		World.SURFACE: "res://views/facilities/tower/surface_tower.tscn",
		World.INNER: "res://views/facilities/tower/inner_tower.tscn",
	},
	&"workshop": {
		World.SURFACE: "res://views/facilities/workshop/surface_workshop.tscn",
		World.INNER: "res://views/facilities/workshop/inner_workshop.tscn",
	},
	RESTAURANT: {
		World.SURFACE: "res://views/facilities/restaurant/surface_restaurant.tscn",
		World.INNER: "res://views/facilities/restaurant/inner_potion_room.tscn",
	},
}

var current_world: int = World.SURFACE
var map_view := DEFAULT_MAP_VIEW
var _changing_scene := false

@onready var _transition := WORLD_TRANSITION.instantiate() as WorldTransition


func _ready() -> void:
	add_child(_transition)
	get_tree().scene_changed.connect(_update_scene_audio)


func _update_scene_audio() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		GameAudio.update_music(scene.scene_file_path, current_world == World.INNER)
		var tower_outdoors := is_in_facility(TOWER, current_world) and GameSession.chapter_number() == 4 and GameSession.story_stage() in ["plaza", "couple"]
		GameAudio.update_room_tone(scene.scene_file_path, tower_outdoors)


func open_facility(facility_id: StringName, world := -1) -> void:
	var target := current_world if world == -1 else world
	await _open_facility_in_world(facility_id, target, target != current_world)


func open_story_cutaway(facility_id: StringName, world: int) -> void:
	var scene_path: String = FACILITY_SCENES.get(facility_id, {}).get(world, "")
	if not scene_path.is_empty():
		await _change_scene(scene_path, world, Motion.TRAVEL)


func shift_map_world() -> void:
	# An empty scene path updates the loaded map without reloading it.
	if is_on_map() and GameSession.is_shift_enabled():
		var shifted := await _change_scene("", _other_world(current_world), Motion.SHIFT)
		if shifted and GameSession.chapter_number() == 1:
			GameSession.on_map_arrival()


func world_name(world: int) -> String:
	return "阿美希特" if world == World.INNER else "卡格维尔"

func location_name(facility_id: StringName, world: int) -> String:
	return LOCATION_NAMES.get(facility_id, ["目的地", "目的地"])[int(world == World.INNER)]



func shift_facility(facility_id: StringName, source_world: int, scripted := false) -> void:
	if not scripted and not GameSession.is_shift_enabled():
		return
	if facility_id == &"street":
		await shift_map_world()
	else:
		await _open_facility_in_world(facility_id, _other_world(source_world), true)


func return_to_map(world: int) -> void:
	var already_on_map := is_on_map()
	var motion := Motion.TRAVEL if is_in_game() and not already_on_map else Motion.IMMEDIATE
	if already_on_map and world != current_world:
		motion = Motion.SHIFT
	if await _change_scene("" if already_on_map else MAP_SCENE, world, motion):
		GameSession.on_map_arrival()


func open_story_view(world := -1) -> void:
	await _change_scene(FUSION_SCENE, current_world if world == -1 else world, Motion.TRAVEL)


func open_home() -> bool:
	var opened := await _change_scene(HOME_SCENE, current_world)
	if opened:
		map_view = DEFAULT_MAP_VIEW
	return opened


func open_chapter_ending(world: int) -> bool:
	return await _change_scene(CHAPTER_ENDING_SCENE, world)


func is_on_chapter_ending() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == CHAPTER_ENDING_SCENE


func is_on_home() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == HOME_SCENE


func is_in_game() -> bool:
	if is_on_map():
		return true
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path == FUSION_SCENE:
		return true
	for facility_id: StringName in FACILITY_SCENES:
		for world: int in FACILITY_SCENES[facility_id]:
			if is_in_facility(facility_id, world):
				return true
	return false


func is_on_map() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == MAP_SCENE


func is_in_facility(facility_id: StringName, world: int) -> bool:
	var scene := get_tree().current_scene
	var paths: Dictionary = FACILITY_SCENES.get(facility_id, {})
	return scene != null and scene.scene_file_path == paths.get(world, "")


func is_at_location(facility_id: StringName, world: int) -> bool:
	if current_world != world:
		return false
	if facility_id == STATION:
		return is_on_map()
	return is_in_facility(facility_id, world)


func is_changing_scene() -> bool:
	return _changing_scene


func present_story_transition(change: Callable) -> void:
	if _changing_scene:
		return
	_changing_scene = true
	await _transition.cover(false, current_world == World.INNER)
	change.call()
	_update_scene_audio()
	await _transition.reveal(false)
	_changing_scene = false


func _other_world(world: int) -> int:
	return World.INNER if world == World.SURFACE else World.SURFACE


func _open_facility_in_world(facility_id: StringName, world: int, play_shift := false) -> void:
	# Station dialogue takes place on the map in both worlds.
	if facility_id == STATION:
		if not is_at_location(facility_id, world):
			if play_shift:
				await _change_scene("" if is_on_map() else MAP_SCENE, world, Motion.SHIFT)
			else:
				await return_to_map(world)
		return

	var scenes: Dictionary = FACILITY_SCENES.get(facility_id, {})
	var scene_path: String = scenes.get(world, "")
	if scene_path.is_empty():
		return
	var motion := Motion.TRAVEL if is_in_game() else Motion.IMMEDIATE
	if await _change_scene(scene_path, world, Motion.SHIFT if play_shift else motion):
		GameAudio.enter_facility(facility_id, world == World.INNER, play_shift)
		GameSession.on_facility_arrival(facility_id)


func _change_scene(scene_path: String, world: int, motion := Motion.IMMEDIATE) -> bool:
	if _changing_scene:
		return false

	_changing_scene = true
	var animate := motion != Motion.IMMEDIATE
	var shift := motion == Motion.SHIFT
	if animate:
		await _transition.cover(shift, world == World.INNER)

	var previous_world := current_world
	if scene_path.is_empty():
		current_world = world
		_update_scene_audio()
	else:
		var tree := get_tree()
		var result := tree.change_scene_to_file(scene_path)
		if result == OK:
			current_world = world
			await tree.scene_changed
		else:
			push_error("Could not open scene '%s': %s" % [scene_path, error_string(result)])
			if animate:
				await _transition.reveal(shift)
			_changing_scene = false
			return false

	if previous_world != current_world:
		world_changed.emit(current_world)

	if animate:
		await _transition.reveal(shift)
	_changing_scene = false
	return true
