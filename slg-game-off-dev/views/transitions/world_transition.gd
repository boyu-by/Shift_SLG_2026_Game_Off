class_name WorldTransition
extends CanvasLayer

const COVER_TIME := 0.40
const HOLD_TIME := 0.095
const REVEAL_TIME := 0.38
const TRAVEL_COVER_TIME := 0.103
const TRAVEL_REVEAL_TIME := 0.18
const SURFACE_EDGE := Color("#ecc084")
const INNER_EDGE := Color("#ccaff5")
const SURFACE_SHADOW := Color("#1b141b")
const INNER_SHADOW := Color("#141428")

var _target_inner := false

@onready var _overlay: Control = $Overlay
@onready var _wipe: ColorRect = $Overlay/Curtain
@onready var _curtain: ShaderMaterial = _wipe.material
@onready var _fade: ColorRect = $Overlay/TravelFade
@onready var _travel: ShaderMaterial = _fade.material


func cover(shift: bool, inner: bool) -> void:
	_target_inner = inner
	_wipe.visible = shift
	_fade.visible = not shift
	_overlay.show()
	if shift:
		GameAudio.play(&"flip", 0.9 if inner else 1.12)
		_set_palette(not inner)
		_set_shift_cover(0.0)
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_method(_set_shift_cover, 0.0, 1.0, COVER_TIME)
		await tween.finished
	else:
		_travel.set_shader_parameter(&"shadow_color", INNER_SHADOW if inner else SURFACE_SHADOW)
		_set_travel(0.0)
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_method(_set_travel, 0.0, 1.0, TRAVEL_COVER_TIME)
		await tween.finished


func reveal(shift: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if shift:
		tween.tween_method(_set_shift_palette, 0.0, 1.0, HOLD_TIME)
		tween.tween_method(_set_shift_reveal, 1.0, 0.0, REVEAL_TIME)
	else:
		tween.tween_method(_set_travel, 1.0, 0.0, TRAVEL_REVEAL_TIME)
	await tween.finished
	_overlay.hide()


func _set_palette(inner: bool) -> void:
	_curtain.set_shader_parameter(&"edge_color", INNER_EDGE if inner else SURFACE_EDGE)
	_curtain.set_shader_parameter(&"trail_color", SURFACE_EDGE if inner else INNER_EDGE)


func _set_shift_cover(value: float) -> void:
	_curtain.set_shader_parameter(&"progress", value)
	_aim_needle(lerpf(-0.65, 1.3, value))


func _set_shift_palette(ratio: float) -> void:
	var forward := ratio if _target_inner else 1.0 - ratio
	_curtain.set_shader_parameter(&"edge_color", SURFACE_EDGE.lerp(INNER_EDGE, forward))
	_curtain.set_shader_parameter(&"trail_color", INNER_EDGE.lerp(SURFACE_EDGE, forward))
	_aim_needle(lerpf(1.3, 2.42, ratio))


func _set_shift_reveal(value: float) -> void:
	_curtain.set_shader_parameter(&"progress", value)
	_aim_needle(lerpf(3.68, 2.42, value))


func _aim_needle(angle: float) -> void:
	_curtain.set_shader_parameter(&"needle_angle", angle if _target_inner else -angle)


func _set_travel(value: float) -> void:
	_travel.set_shader_parameter(&"progress", value)
