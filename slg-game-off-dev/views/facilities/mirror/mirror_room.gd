extends "res://views/facilities/facility_room.gd"

const ChapterThree := preload("res://app/story/chapter_three.gd")
const LIBRARY_MIRROR_FEET := Vector2(434, 267)
const RESIDENCE_MIRROR_FEET := Vector2(454, 265)

@export var opposite_portrait: Texture2D

@onready var _glass: ColorRect = $Interface/MirrorGlass
@onready var _portrait_mirror: Panel = $Interface/PortraitMirror
@onready var _portrait: TextureRect = $Interface/PortraitMirror/Glass/Portrait
var _at_mirror := false
var _patrol_placed := false
var _conversation_locked := false
var _reflection_motion: Tween

@onready var _actor: FacilityActor = $Interface/Resident
@onready var _mirror_hotspot: SpriteHotspot = $Interface/InspectMirror


func _ready() -> void:
	super._ready()
	(_glass.material as ShaderMaterial).set_shader_parameter(&"mirror_size", _glass.size)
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
	var speaking := DialogueSystem.is_open_for(facility_id)
	_portrait_mirror.visible = _portrait.visible and speaking
	if speaking == _conversation_locked:
		return
	_conversation_locked = speaking
	if _conversation_locked:
		_actor.stand_at_facing(_mirror_feet(), _glass.get_rect().get_center())
	else:
		_place_actor()


func mirror_counterpart_portrait() -> Texture2D:
	return opposite_portrait


func start_glimpse_approach() -> void:
	_actor.approach_and_face(_mirror_feet(), _glass.get_rect().get_center())


func play_glimpse_reaction() -> void:
	if _reflection_motion != null:
		_reflection_motion.kill()
	_reflection_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_reflection_motion.tween_method(_set_reflection_glow, 0.0, 0.65, 0.28)
	_reflection_motion.tween_method(_set_reflection_glow, 0.65, 0.0, 0.52)


func _set_reflection_glow(value: float) -> void:
	(_glass.material as ShaderMaterial).set_shader_parameter(&"reaction_glow", value)


func _mirror_feet() -> Vector2:
	return LIBRARY_MIRROR_FEET if world == SceneRouter.World.INNER else RESIDENCE_MIRROR_FEET


func _place_actor() -> void:
	if _conversation_locked:
		return
	# Leave the furniture clear during the daily routine and keep the glass in view.
	var beside_mirror := GameSession.chapter_number() != 2 and GameSession.chapter_three_event() != ChapterThree.FIRST
	if _patrol_placed and _at_mirror == beside_mirror:
		return
	_at_mirror = beside_mirror
	var origin: Vector2
	var offsets: PackedVector2Array
	if _at_mirror:
		if _patrol_placed:
			_actor.approach_and_face(_mirror_feet(), _glass.get_rect().get_center())
		else:
			_actor.stand_at_facing(_mirror_feet(), _glass.get_rect().get_center())
		_patrol_placed = true
		return
	elif world == SceneRouter.World.INNER:
		origin = _actor.position_for_feet(Vector2(211, 282.5))
		offsets = PackedVector2Array([Vector2.ZERO, Vector2(17, 4), Vector2(28, 13), Vector2(38, -2)])
	else:
		origin = _actor.position_for_feet(Vector2(220, 285.5))
		offsets = PackedVector2Array([Vector2.ZERO, Vector2(17, 2), Vector2(25, -4)])
	if _patrol_placed:
		_actor.move_patrol_to(origin, offsets)
	else:
		_actor.set_patrol(origin, offsets)
	_patrol_placed = true
