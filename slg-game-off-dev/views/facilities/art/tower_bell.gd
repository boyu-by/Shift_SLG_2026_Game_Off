extends "res://views/facilities/art/room_art_hotspot.gd"

const BellSound := preload("res://views/story/bell_sound.gd")

@onready var _bell: Sprite2D = %BellSprite

var _swing: Tween
var _resonance := 1.0
var _echo: Node2D


func _ready() -> void:
	super._ready()
	_echo = Node2D.new()
	add_child(_echo)
	_echo.draw.connect(_draw_echo)
	activated.connect(_ring)


func _ring() -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return
	if _swing != null and _swing.is_running():
		return

	var idle_tooltip := tooltip_text
	tooltip_text = ""
	set_highlight_suppressed(true)
	_swing = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_swing.tween_property(_bell, "rotation", 0.20, 0.14)
	_swing.tween_callback(_strike)
	_swing.tween_property(_bell, "rotation", -0.17, 0.24)
	_swing.tween_property(_bell, "rotation", 0.09, 0.20)
	_swing.tween_property(_bell, "rotation", -0.04, 0.16)
	_swing.tween_property(_bell, "rotation", 0.0, 0.12)
	_swing.finished.connect(func() -> void:
		tooltip_text = idle_tooltip
		set_highlight_suppressed(false)
	)


func _strike() -> void:
	BellSound.ring(self, -13.5)
	var echo := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	echo.tween_method(_set_resonance, 0.0, 1.0, 0.84)


func _set_resonance(value: float) -> void:
	_resonance = value
	_echo.queue_redraw()


func _draw_echo() -> void:
	if _resonance >= 1.0 or not is_visible_in_tree():
		return
	var hue := Color("#d9c2f9") if SceneRouter.current_world == SceneRouter.World.INNER else Color("#f2c18a")
	var radius := lerpf(12.0, 48.0, _resonance)
	var center := size * 0.5
	var ink := Color(hue, (1.0 - _resonance) * 0.36)
	_echo.draw_arc(center, radius, PI * 0.78, PI * 1.21, 26, ink, 1.4, true)
	_echo.draw_arc(center, radius, -PI * 0.21, PI * 0.22, 26, ink, 1.4, true)
