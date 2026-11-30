extends "res://views/facilities/facility_room.gd"

const ChapterThree := preload("res://app/story/chapter_three.gd")

@export var opposite_portrait: Texture2D

@onready var _glass: ColorRect = $Interface/MirrorGlass
@onready var _portrait_mirror: Panel = $Interface/PortraitMirror
@onready var _portrait: TextureRect = $Interface/PortraitMirror/Glass/Portrait
var _at_mirror := false
var _patrol_placed := false

@onready var _actor: FacilityActor = $Interface/Resident


func _ready() -> void:
	super._ready()
	(_glass.material as ShaderMaterial).set_shader_parameter(&"mirror_size", _glass.size)
	_portrait.texture = opposite_portrait
	_actor.activated.connect(GameSession.open_mirror_interaction)
	$Interface/InspectMirror.activated.connect(GameSession.open_mirror_interaction)
	GameSession.state_changed.connect(_refresh_room)
	DialogueSystem.dialogue_visibility_changed.connect(_refresh_portrait_mirror)
	_refresh_room()


func _refresh_room() -> void:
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


func _place_actor() -> void:
	# Leave the furniture clear during the daily routine and keep the glass in view.
	var beside_mirror := GameSession.chapter_three_event() != ChapterThree.FIRST
	if _patrol_placed and _at_mirror == beside_mirror:
		return
	_patrol_placed = true
	_at_mirror = beside_mirror
	if world == SceneRouter.World.INNER:
		if _at_mirror:
			_actor.set_patrol(Vector2(398, 228), PackedVector2Array([
				Vector2.ZERO, Vector2(16, 2), Vector2(8, 14), Vector2(-8, 11),
			]))
		else:
			_actor.set_patrol(Vector2(191, 241), PackedVector2Array([
				Vector2.ZERO, Vector2(35, -2), Vector2(59, 5), Vector2(30, 17),
			]))
	elif _at_mirror:
		_actor.set_patrol(Vector2(426, 225), PackedVector2Array([
			Vector2.ZERO, Vector2(9, -6), Vector2(3, -11), Vector2(-7, 1),
		]))
	else:
		_actor.set_patrol(Vector2(235, 198), PackedVector2Array([
			Vector2.ZERO, Vector2(12, 2), Vector2(17, 10), Vector2(0, 10),
		]))
