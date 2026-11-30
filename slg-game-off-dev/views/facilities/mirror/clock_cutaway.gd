extends Control

# Close up on the clock face. Positive angles move the hands clockwise.
var minute_angle := deg_to_rad(42.0):
	set(value):
		minute_angle = value
		queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	modulate.a = 0.0


func play(reverse_hand := true) -> void:
	var motion := create_tween()
	motion.tween_property(self, "modulate:a", 1.0, 0.32)
	motion.tween_property(self, "minute_angle", deg_to_rad(48.0), 0.4)
	motion.tween_interval(0.24)
	if reverse_hand:
		motion.tween_property(self, "minute_angle", deg_to_rad(42.0), 0.13)
	motion.tween_interval(0.5)
	motion.tween_property(self, "minute_angle", deg_to_rad(54.0), 0.24)
	motion.tween_interval(0.3)
	motion.tween_property(self, "modulate:a", 0.0, 0.42)
	await motion.finished


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#141222"))
	var center := (size * 0.5).round()
	draw_circle(center, 119, Color("#221d2b"))
	draw_circle(center, 108, Color("#413039"))
	draw_circle(center, 102, Color("#956344"))
	draw_circle(center, 97, Color("#dfab65"))
	draw_circle(center, 93, Color("#50372e"))
	draw_circle(center, 87, Color("#f2d7a3"))
	draw_arc(center, 78, 0, TAU, 80, Color("#af7750"), 1.0, true)
	for mark in 60:
		var direction := Vector2.UP.rotated(TAU * mark / 60.0)
		var major := mark % 5 == 0
		draw_line(center + direction * (64.0 if major else 71.0), center + direction * 76.0,
			Color("#543943") if major else Color("#ad7650"), 3.0 if major else 1.0, true)
	_draw_hand(center, deg_to_rad(218.0), 42.0, 6.0)
	_draw_hand(center, minute_angle, 63.0, 4.0)
	draw_circle(center, 6, Color("#4f3940"))
	draw_circle(center, 2, Color("#d59258"))


func _draw_hand(center: Vector2, radians: float, length: float, width: float) -> void:
	var direction := Vector2.UP.rotated(radians)
	var side := direction.orthogonal() * width
	draw_colored_polygon(PackedVector2Array([
		center - direction * 10.0,
		center + direction * 13.0 + side,
		center + direction * length,
		center + direction * 13.0 - side,
	]), Color("#45333b"))
