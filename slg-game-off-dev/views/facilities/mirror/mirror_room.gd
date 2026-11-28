extends "res://views/facilities/facility_room.gd"

@onready var _glass: ColorRect = $Interface/MirrorGlass
@onready var _actor: SpriteHotspot = $Interface/Resident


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

	# Leave the books or table for the first visit, then stand by the glass.
	var beside_mirror := GameSession.chapter_three_event() != &"ch3_01"
	var target_x := 437.0 if world == SceneRouter.World.SURFACE else 371.0
	_actor.position.x = target_x if beside_mirror else (220.0 if world == SceneRouter.World.SURFACE else 156.0)
