extends "res://views/facilities/facility_room.gd"

const ChapterThree := preload("res://app/story/chapter_three.gd")

@export var opposite_portrait: Texture2D

@onready var _glass: ColorRect = $Interface/MirrorGlass
@onready var _portrait_mirror: Panel = $Interface/PortraitMirror
@onready var _portrait: TextureRect = $Interface/PortraitMirror/Glass/Portrait
var _at_mirror := false
var _patrol_placed := false

@onready var _actor: FacilityActor = $Interface/Resident
@onready var _mirror_hotspot: SpriteHotspot = $Interface/InspectMirror


func _ready() -> void:
	super._ready()
	(_glass.material as ShaderMaterial).set_shader_parameter(&"mirror_size", _glass.size)
	(_glass.material as ShaderMaterial).set_shader_parameter(&"actor_offset", 0.0)
	_portrait.texture = opposite_portrait
	_actor.activated.connect(GameSession.open_mirror_interaction)
	_mirror_hotspot.activated.connect(GameSession.open_mirror_interaction)
	GameSession.state_changed.connect(_refresh_room)
	DialogueSystem.dialogue_visibility_changed.connect(_refresh_portrait_mirror)
	_refresh_room()


func _refresh_room() -> void:
	var can_interact := GameSession.is_mirror_interaction_available()
	_mirror_hotspot.visible = can_interact
	_actor.set_clickable(can_interact)
	_actor.mouse_filter = Control.MOUSE_FILTER_STOP if can_interact else Control.MOUSE_FILTER_IGNORE
	_actor.focus_mode = Control.FOCUS_ALL if can_interact else Control.FOCUS_NONE
	var display := GameSession.mirror_display_level()
	var show_actor := display == 2
	(_glass.material as ShaderMaterial).set_shader_parameter("show_actor", show_actor)
	_portrait.visible = show_actor
	_refresh_portrait_mirror()
	var connected := display > 0
	if connected and not _glass.visible:
		_glass.modulate.a = 0.0
		_glass.show()
		create_tween().tween_property(_glass, "modulate:a", 1.0, 0.35)
	elif not connected:
		_glass.hide()

	_place_actor()


func _refresh_portrait_mirror() -> void:
	_portrait_mirror.visible = _portrait.visible and DialogueSystem.is_open_for(facility_id)


func mirror_counterpart_portrait() -> Texture2D:
	return opposite_portrait


func start_glimpse_approach() -> void:
	var feet := Vector2(435, 252) if world == SceneRouter.World.INNER else Vector2(391, 242)
	_actor.walk_cinematic_to(_actor.position_for_feet(feet))


func play_glimpse_reaction() -> void:
	var start := _actor.position
	_actor.walk_cinematic_to(start + Vector2(7, 0))
	var motion := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if world == SceneRouter.World.INNER:
		motion.tween_interval(0.50)
		motion.tween_callback(_actor.walk_cinematic_to.bind(start))
	else:
		motion.tween_property(_glass.material, "shader_parameter/actor_offset", -0.12, 0.32)


func _place_actor() -> void:
	# Leave the furniture clear during the daily routine and keep the glass in view.
	var beside_mirror := GameSession.chapter_number() != 2 and GameSession.chapter_three_event() != ChapterThree.FIRST
	if _patrol_placed and _at_mirror == beside_mirror:
		return
	_at_mirror = beside_mirror
	var origin: Vector2
	var offsets: PackedVector2Array
	if world == SceneRouter.World.INNER:
		if _at_mirror:
			origin = _actor.position_for_feet(Vector2(435, 253))
			offsets = PackedVector2Array([Vector2.ZERO, Vector2(6, 5), Vector2(-4, 10), Vector2(-5, 2)])
		else:
			origin = Vector2(191, 241)
			offsets = PackedVector2Array([
				Vector2.ZERO, Vector2(35, -2), Vector2(59, 5), Vector2(30, 17),
			])
	elif _at_mirror:
		origin = _actor.position_for_feet(Vector2(452, 266))
		offsets = PackedVector2Array([Vector2.ZERO, Vector2(9, 0), Vector2(1, 12), Vector2(-2, 6)])
	else:
		origin = _actor.position_for_feet(Vector2(252, 248))
		offsets = PackedVector2Array([Vector2.ZERO, Vector2(12, 2), Vector2(17, 10), Vector2(0, 10)])
	if _patrol_placed:
		_actor.move_patrol_to(origin, offsets)
	else:
		_actor.set_patrol(origin, offsets)
	_patrol_placed = true
