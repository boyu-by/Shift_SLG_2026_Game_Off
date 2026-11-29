extends "res://views/facilities/facility_room.gd"

@onready var _glass: ColorRect = $Interface/MirrorGlass
var _at_mirror := false
var _patrol_placed := false

@onready var _actor: FacilityActor = $Interface/Resident


func _ready() -> void:
	super._ready()
	_actor.activated.connect(GameSession.open_mirror_interaction)
	$Interface/InspectMirror.pressed.connect(GameSession.open_mirror_interaction)
	GameSession.state_changed.connect(_refresh_room)
	_refresh_room()


func _refresh_room() -> void:
	var display := GameSession.mirror_display_level()
	(_glass.material as ShaderMaterial).set_shader_parameter("show_actor", display == 2)
	var connected := display > 0
	if connected and not _glass.visible:
		_glass.modulate.a = 0.0
		_glass.show()
		create_tween().tween_property(_glass, "modulate:a", 1.0, 0.35)
	elif not connected:
		_glass.hide()

	_place_actor()


func _place_actor() -> void:
	# The daily routine starts by the books or kitchen. Later visits are near the mirror.
	var beside_mirror := GameSession.chapter_three_event() != &"ch3_01"
	if _patrol_placed and _at_mirror == beside_mirror:
		return
	_patrol_placed = true
	_at_mirror = beside_mirror
	if world == SceneRouter.World.SURFACE:
		if _at_mirror:
			_actor.set_patrol(Vector2(429, 224), PackedVector2Array([
				Vector2.ZERO, Vector2(35, -4), Vector2(27, 9), Vector2(-13, 11),
			]))
		else:
			_actor.set_patrol(Vector2(220, 219), PackedVector2Array([
				Vector2.ZERO, Vector2(63, 1), Vector2(87, 11), Vector2(31, 14),
			]))
	elif _at_mirror:
		_actor.set_patrol(Vector2(370, 215), PackedVector2Array([
			Vector2.ZERO, Vector2(32, -3), Vector2(36, 7), Vector2(-19, 12),
		]))
	else:
		_actor.set_patrol(Vector2(175, 214), PackedVector2Array([
			Vector2.ZERO, Vector2(56, 4), Vector2(79, 13), Vector2(30, 16),
		]))
