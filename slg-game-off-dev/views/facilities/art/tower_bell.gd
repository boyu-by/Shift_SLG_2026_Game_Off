extends "res://views/facilities/art/room_art_hotspot.gd"

@onready var _bell: Sprite2D = %BellSprite

var _swing: Tween


func _ready() -> void:
	super._ready()
	activated.connect(_ring)


func _ring() -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return
	if _swing != null and _swing.is_running():
		return

	_swing = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_swing.tween_property(_bell, "rotation", 0.20, 0.14)
	_swing.tween_property(_bell, "rotation", -0.17, 0.24)
	_swing.tween_property(_bell, "rotation", 0.09, 0.20)
	_swing.tween_property(_bell, "rotation", -0.04, 0.16)
	_swing.tween_property(_bell, "rotation", 0.0, 0.12)
