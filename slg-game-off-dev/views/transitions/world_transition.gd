class_name WorldTransition
extends CanvasLayer

const COVER_TIME := 0.43
const HOLD_TIME := 0.045
const REVEAL_TIME := 0.39
const TRAVEL_COVER_TIME := 0.085
const TRAVEL_REVEAL_TIME := 0.13
const SURFACE_EDGE := Color("#f5bd70")
const INNER_EDGE := Color("#cc9ff8")

@onready var _overlay: Control = $Overlay
@onready var _wipe: ColorRect = $Overlay/Curtain
@onready var _curtain: ShaderMaterial = $Overlay/Curtain.material
@onready var _fade: ColorRect = $Overlay/TravelFade


func cover(shift: bool, inner: bool) -> void:
	_wipe.visible = shift
	_fade.visible = not shift
	if shift:
		_curtain.set_shader_parameter(&"edge_color", INNER_EDGE if inner else SURFACE_EDGE)
		_set_progress(0.0)
	else:
		_fade.modulate.a = 0.0
	_overlay.show()

	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if shift:
		tween.tween_method(_set_progress, 0.0, 1.0, COVER_TIME)
	else:
		tween.tween_property(_fade, "modulate:a", 1.0, TRAVEL_COVER_TIME)
	await tween.finished


func reveal(shift: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if shift:
		tween.tween_interval(HOLD_TIME)
		tween.tween_method(_set_progress, 1.0, 0.0, REVEAL_TIME)
	else:
		tween.tween_property(_fade, "modulate:a", 0.0, TRAVEL_REVEAL_TIME)
	await tween.finished
	_overlay.hide()


func _set_progress(progress: float) -> void:
	_curtain.set_shader_parameter("progress", progress)
