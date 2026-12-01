extends "res://views/facilities/facility_room.gd"

const ACTOR_SCENE := preload("res://views/facilities/facility_actor.tscn")
const ESCORT_CAST := {
	SceneRouter.World.SURFACE: [
		["警察", preload("res://assets/chapter1/police_sprite.tres")],
		["差分机操作员", preload("res://assets/chapter1/operator_sprite.tres")],
	],
	SceneRouter.World.INNER: [
		["侦探", preload("res://assets/chapter1/detective_sprite.tres")],
		["术式学徒", preload("res://assets/chapter1/apprentice_sprite.tres")],
	],
}

@export var training_stage: StringName

@onready var _actors: Control = $Interface/TrainingActors
@onready var _device := get_node_or_null("Interface/TrainingDevice") as Control
@onready var _repair_motion := get_node_or_null("RepairMotion") as AnimationPlayer
@onready var _sailor := get_node_or_null("Interface/TrainingActors/Sailor") as SpriteHotspot
@onready var _hunter := get_node_or_null("Interface/TrainingActors/Hunter") as SpriteHotspot
@onready var _potion_sample := get_node_or_null("Interface/TrainingDevice/Workbench/SampleDish") as CanvasItem
@onready var _rust_leaves := get_node_or_null("Interface/TrainingDevice/Workbench/RustLeaves") as CanvasItem
var _escort_group: Control


func _ready() -> void:
	super._ready()
	for actor: SpriteHotspot in _actors.get_children():
		if actor == _sailor:
			actor.activated.connect(GameSession.talk_to_sailor)
		elif actor == _hunter:
			actor.activated.connect(GameSession.talk_to_hunter)
		else:
			actor.activated.connect(_open_training)
	if _device is SpriteHotspot:
		_device.activated.connect(_open_device)
	elif _device is BaseButton:
		_device.pressed.connect(_open_device)
	if facility_id == SceneRouter.RESTAURANT:
		_add_escort_cast()
	GameSession.state_changed.connect(_refresh_training)
	_refresh_training()


func _open_training() -> void:
	GameSession.open_early_facility(facility_id)


func _open_device() -> void:
	if training_stage == &"alchemy":
		GameSession.open_potion_workbench()
	else:
		_open_training()


func play_workbench_anomaly() -> void:
	if facility_id != &"workshop" or _device == null:
		return
	var inner := world == SceneRouter.World.INNER
	var assistant := _actors.get_child(0) as FacilityActor
	var vapor_color := Color("#ccb1ff") if inner else Color("#f0e0c7")
	var source := _device.position + _device.size * Vector2(0.57, 0.4)
	var target := assistant.position + assistant.size * Vector2(0.47, 0.47)
	var cloud := Node2D.new()
	$Interface.add_child(cloud)
	var flight := create_tween().set_parallel(true)
	for index in 14:
		var particle := Polygon2D.new()
		var radius := 2.0 + float(index % 4)
		particle.polygon = PackedVector2Array([
			Vector2(0, -radius), Vector2(radius, 0), Vector2(0, radius), Vector2(-radius, 0),
		])
		particle.color = vapor_color
		particle.position = source
		particle.modulate.a = 0.0
		cloud.add_child(particle)
		var delay := 0.036 * index
		var scatter := Vector2((index % 5 - 2) * 5.0, -7.0 + sin(index * 3.1) * 12.0)
		flight.tween_property(particle, "modulate:a", 0.85, 0.10).set_delay(delay)
		flight.tween_property(particle, "position", target + scatter, 0.43).set_delay(delay)
		flight.tween_property(particle, "modulate:a", 0.0, 0.23).set_delay(delay + 0.24)
	flight.finished.connect(cloud.queue_free)
	assistant.walk_cinematic_to(assistant.position + Vector2(17, 6))


func _add_escort_cast() -> void:
	_escort_group = Control.new()
	_escort_group.name = "EscortCast"
	_escort_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Interface.add_child(_escort_group)
	$Interface.move_child(_escort_group, _hud.get_index())
	var positions := [Vector2(374, 286), Vector2(439, 256)] if world == SceneRouter.World.SURFACE else [
		Vector2(267, 269), Vector2(377, 289),
	]
	var patrols := [
		PackedVector2Array([Vector2.ZERO, Vector2(14, 0), Vector2(4, 7)]),
		PackedVector2Array([Vector2.ZERO, Vector2(5, 0), Vector2(-1, 8), Vector2(-7, 12)]),
	] if world == SceneRouter.World.SURFACE else [
		PackedVector2Array([Vector2.ZERO, Vector2(9, -4), Vector2(5, 5)]),
		PackedVector2Array([Vector2.ZERO, Vector2(8, -1), Vector2(5, 5)]),
	]
	for index in ESCORT_CAST[world].size():
		var entry: Array = ESCORT_CAST[world][index]
		var actor := ACTOR_SCENE.instantiate() as FacilityActor
		actor.display_name = entry[0]
		actor.texture = entry[1]
		actor.position = actor.position_for_feet(positions[index])
		actor.patrol_offsets = patrols[index]
		actor.patrol_speed = 14.0
		actor.patrol_start_delay = index * 0.55
		actor.activated.connect(_open_training)
		_escort_group.add_child(actor)


func _refresh_training() -> void:
	var local_prompt := GameSession.facility_prompt(facility_id)
	var chapter := GameSession.chapter_number()
	if chapter > 0 and training_stage == &"alchemy":
		local_prompt = "炼药台"
	var stage := GameSession.story_stage()
	var has_escort := _escort_group != null and chapter == 1 and stage == "escort"
	if _escort_group != null:
		_escort_group.visible = has_escort
	var assistant_present := (chapter == 2 and stage == "work" and facility_id == &"workshop") or (
		facility_id == SceneRouter.RESTAURANT and (
			(chapter == 2 and stage in ["followup", "glimpse"]) or (chapter == 3 and stage == "tea")
		)
	)
	var sailor_present := _sailor != null and not has_escort and GameSession.sailor_visit_active()
	var hunter_present := _hunter != null and not has_escort and GameSession.hunter_visit_active(world)
	for actor: Control in _actors.get_children():
		if actor == _sailor:
			actor.visible = sailor_present
		elif actor == _hunter:
			actor.visible = hunter_present
		else:
			actor.visible = assistant_present
	_actors.visible = not has_escort and (assistant_present or sailor_present or hunter_present)
	_show_ambient_actors(not _actors.visible and not has_escort)
	if _device != null:
		_device.visible = not local_prompt.is_empty()
		_device.tooltip_text = local_prompt
		if _device is SpriteHotspot:
			_device.display_name = local_prompt
	if _potion_sample != null:
		_potion_sample.visible = GameSession.iron_sample_active()
		_rust_leaves.visible = _potion_sample.visible
	if _repair_motion != null and GameSession.is_story_node_complete(&"M2-001") and not _repair_motion.is_playing():
		_repair_motion.play(&"running")
