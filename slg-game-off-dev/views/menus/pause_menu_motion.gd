extends Control

const Motion := preload("res://views/ui/panel_motion.gd")


func _ready() -> void:
	if SceneRouter.current_world == SceneRouter.World.INNER:
		$Shade.color = Color(0.077, 0.061, 0.14, 0.71)
	Motion.reveal($Center/Panel)
