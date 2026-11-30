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
const FACILITY_SCENES := {
	&"warehouse": {World.SURFACE: WAREHOUSE_SCENE, World.INNER: WAREHOUSE_SCENE},
	&"mirror": {
		World.SURFACE: "res://views/facilities/mirror/residence.tscn",
		World.INNER: "res://views/facilities/mirror/library.tscn",
	},
	STATION: {
		World.INNER: "res://views/facilities/hub/inner_hub.tscn",
	},
	TOWER: {
		World.SURFACE: "res://views/facilities/tower/surface_tower.tscn",
		World.INNER: "res://views/facilities/tower/inner_tower.tscn",
	},
	&"workshop": {
		World.SURFACE: "res://views/facilities/workshop/surface_workshop.tscn",
		World.INNER: "res://views/facilities/workshop/inner_workshop.tscn",
	},
	&"restaurant": {
		World.SURFACE: "res://views/facilities/restaurant/surface_restaurant.tscn",
		World.INNER: "res://views/facilities/restaurant/inner_restaurant.tscn",
	},
	&"shop": {
		World.SURFACE: "res://views/facilities/shop/surface_shop.tscn",
		World.INNER: "res://views/facilities/shop/inner_shop.tscn",
	},
}

var current_world: int = World.SURFACE
var map_view := DEFAULT_MAP_VIEW
var _changing_scene := false

@onready var _transition := WORLD_TRANSITION.instantiate() as WorldTransition


func _ready() -> void:
	add_child(_transition)


func open_facility(facility_id: StringName, world := -1) -> void:
	var target := current_world if world == -1 else world
	await _open_facility_in_world(facility_id, target, target != current_world)


func shift_map_world() -> void:
	# An empty scene path updates the loaded map without reloading it.
	if is_on_map() and GameSession.is_shift_enabled():
		await _change_scene("", _other_world(current_world), Motion.SHIFT)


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
	await _change_scene("" if already_on_map else MAP_SCENE, world, motion)
	GameSession.on_map_arrival()


func open_story_view() -> void:
	await _change_scene(FUSION_SCENE, current_world, Motion.TRAVEL)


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
	if _is_surface_station(facility_id, world):
		return is_on_map()
	return is_in_facility(facility_id, world)


func is_changing_scene() -> bool:
	return _changing_scene


func _other_world(world: int) -> int:
	return World.INNER if world == World.SURFACE else World.SURFACE


func _is_surface_station(facility_id: StringName, world: int) -> bool:
	return facility_id == STATION and world == World.SURFACE


func _open_facility_in_world(facility_id: StringName, world: int, play_shift := false) -> void:
	# Surface station dialogue takes place on the map. The inner inn still has a room.
	if _is_surface_station(facility_id, world):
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
	var motion := Motion.TRAVEL if is_on_map() else Motion.IMMEDIATE
	await _change_scene(scene_path, world, Motion.SHIFT if play_shift else motion)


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
