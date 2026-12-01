extends Control

const BellSound := preload("res://views/story/bell_sound.gd")

var _minute_angle := deg_to_rad(42.0)
var _resonance := 1.0
var _offset := 2.0
var _inner := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_inner = SceneRouter.current_world == SceneRouter.World.INNER
	modulate.a = 0.0


func play(reverse_hand := true) -> void:
	var motion := create_tween().set_trans(Tween.TRANS_SINE)
	motion.tween_property(self, "modulate:a", 1.0, 0.32)
	motion.parallel().tween_method(_set_offset, 11.0, 0.0, 0.62)
	motion.tween_callback(_strike.bind(-11.0))
	motion.tween_method(_set_minute, deg_to_rad(42.0), deg_to_rad(48.0), 0.32)
	if reverse_hand:
		motion.tween_method(_set_minute, deg_to_rad(48.0), deg_to_rad(42.0), 0.13)
	motion.tween_interval(0.51 if _inner else 0.48)
	motion.tween_callback(_strike.bind(-16.0))
	motion.tween_method(_set_minute, deg_to_rad(42.0 if reverse_hand else 48.0), deg_to_rad(54.0), 0.25)
	motion.tween_interval(0.28)
	motion.tween_property(self, "modulate:a", 0.0, 0.37)
	await motion.finished


func _strike(volume: float) -> void:
	BellSound.ring(get_tree().current_scene, volume)
	_set_resonance(0.0)
	var shimmer := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	shimmer.tween_method(_set_resonance, 0.0, 1.0, 0.70)


func _set_minute(angle: float) -> void:
	_minute_angle = angle
	queue_redraw()


func _set_offset(offset: float) -> void:
	_offset = offset
	queue_redraw()


func _set_resonance(amount: float) -> void:
	_resonance = amount
	queue_redraw()


func _draw() -> void:
	var center := (size * 0.5 + Vector2(0, _offset)).round()
	var shadow := Color("#181426") if _inner else Color("#1b151c")
	var bevel := Color("#39304d") if _inner else Color("#4b3434")
	var gleam := Color("#d2b8ed") if _inner else Color("#e4ad70")
	var enamel := Color("#a496cf") if _inner else Color("#d8bb85")
	var ink := Color("#3d2c56") if _inner else Color("#593d35")
	draw_rect(Rect2(Vector2.ZERO, size), shadow)
	draw_circle(center, 151, Color(gleam, 0.035))
	draw_circle(center, 132, Color(gleam, 0.055))
	draw_circle(center, 119, bevel)
	draw_circle(center, 111, shadow)
	draw_arc(center, 106, 0.0, TAU, 112, Color(gleam, 0.38), 1.0, true)
	draw_circle(center, 103, ink)
	draw_circle(center, 99, gleam)
	draw_circle(center, 95, enamel.darkened(0.38))
	draw_circle(center, 89, enamel)
	draw_arc(center, 84, 0.0, TAU, 98, Color(ink, 0.55), 1.0, true)
	draw_arc(center, 62, 0.0, TAU, 78, Color(gleam, 0.60), 1.0, true)
	for mark in 60:
		var direction := Vector2.UP.rotated(TAU * mark / 60.0)
		var major := mark % 5 == 0
		draw_line(center + direction * (68.0 if major else 75.0), center + direction * 80.0,
			ink if major else Color(ink, 0.67), 2.6 if major else 1.0, true)
		if mark % 15 == 0:
			draw_circle(center + direction * 103.0, 2.2, gleam.lightened(0.30))
	_draw_hand(center, deg_to_rad(218.0), 41.0, 6.0, ink)
	_draw_hand(center, _minute_angle, 66.0, 3.7, ink)
	draw_circle(center, 7, bevel)
	draw_circle(center, 3.2, gleam)
	if _resonance < 1.0:
		var radius := 110.0 + _resonance * 49.0
		var strength := (1.0 - _resonance) * 0.37
		draw_arc(center, radius, 0.0, TAU, 100, Color(gleam, strength), 1.1, true)


func _draw_hand(center: Vector2, radians: float, length: float, width: float, ink: Color) -> void:
	var direction := Vector2.UP.rotated(radians)
	var side := direction.orthogonal() * width
	draw_colored_polygon(PackedVector2Array([
		center - direction * 10.0,
		center + direction * 13.0 + side,
		center + direction * length,
		center + direction * 13.0 - side,
	]), ink)
