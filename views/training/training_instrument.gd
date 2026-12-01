extends Control

const Art := preload("res://views/ui/ui_art.gd")
const Rules := preload("res://views/training/training_rules.gd")
const VELLUM := Color("#e7d1a7")
const RUNE_LIT := Color("#93ceae")
const RUNE_MISS := Color("#db8d7a")
const METAL_INK := Color("#816143")
const BRASS_SPARK := Color("#f9d486")
const REACTION_GOLD := Color("#f6db92")
const SPECTRUM_PASS := Color("#b8ffd0")
const SPECTRUM_BELOW := Color("#b9d8ff")
const SPECTRUM_ABOVE := Color("#ffc6ae")
const SPECTRUM_OUTLINE := Color("#21192f")
const SPECTRUM_CELL := Vector2(14, 10)
const SPECTRUM_AXIS_MIN := -1.0
const SPECTRUM_AXIS_MAX := 1.4
const SPECTRUM_TIP := Vector2(10, 27)
const DISH_ART: Array[String] = ["stew", "grilled", "cold_salad", "noodle_soup"]
const SEASONING_ART: Array[String] = ["sea_salt", "chili_oil", "aromatic_vinegar", "no_seasoning"]
const CHARGE_STATES: Array[String] = ["empty", "low", "half", "high", "full"]

var exercise: StringName
var inspected := false
var ritual_progress := 0
var ritual_slots: Array[int] = []
var ritual_phase := 0.0
var ritual_running := false
var ritual_failed := false
var ritual_armed := false
var repair_device := &"fan"

var _spectrum_target := Vector2.ZERO
var _spectrum_displayed := Vector2.ZERO
var _spectrum_ready := false
var _spectrum_tween: Tween
var _dish := -1
var _seasoning := -1
var _pulse := 0.0
var _pulse_tween: Tween
var _motion := 0.0
var _motion_tween: Tween
var _completion := false
var _rune_pulse_index := 0
var _rune_pulse_color := RUNE_LIT
var _fan_test := false
var _textures: Dictionary[String, Texture2D] = {}


func reset_visuals() -> void:
	for tween: Tween in [_pulse_tween, _motion_tween, _spectrum_tween]:
		if tween != null:
			tween.kill()
	_dish = -1
	_seasoning = -1
	_completion = false
	_pulse = 0.0
	_motion = 0.0
	_spectrum_target = Vector2.ZERO
	_spectrum_displayed = Vector2.ZERO
	_spectrum_ready = false
	queue_redraw()


func show_meal(dish: int, seasoning: int, animated := true) -> void:
	var selection_changed := _dish != dish or _seasoning != seasoning
	_dish = dish
	_seasoning = seasoning
	if animated and selection_changed:
		_play_motion(0.26)
	queue_redraw()


func show_spectrum(value: Vector2, ready: bool, animated: bool) -> void:
	_spectrum_ready = ready
	if value == _spectrum_target:
		queue_redraw()
		return
	if _spectrum_tween:
		_spectrum_tween.kill()
	_spectrum_target = value
	if animated:
		_spectrum_tween = create_tween()
		_spectrum_tween.tween_method(_move_spectrum_point, _spectrum_displayed, value, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_move_spectrum_point(value)


func play_completion(duration: float) -> void:
	_completion = true
	_play_motion(duration)


func _stamp(key: String, center: Vector2, box: Vector2, tint := Color.WHITE) -> void:
	if not _textures.has(key):
		_textures[key] = Art.texture(key)
	var art := _textures[key]
	var native_size := art.get_size()
	var drawn := native_size * minf(box.x / native_size.x, box.y / native_size.y)
	draw_texture_rect(art, Rect2(center - drawn * 0.5, drawn), false, tint)


func pulse_repair(test: bool) -> void:
	_fan_test = test
	_play_pulse(0.38 if test else 0.52)


func pulse_rune(index: int, succeeded: bool) -> void:
	_rune_pulse_index = index
	_rune_pulse_color = RUNE_LIT if succeeded else RUNE_MISS
	_play_pulse(0.34)


func _play_pulse(duration: float) -> void:
	if _pulse_tween:
		_pulse_tween.kill()
	_update_pulse(1.0)
	_pulse_tween = create_tween()
	_pulse_tween.tween_method(_update_pulse, 1.0, 0.0, duration)


func _play_motion(duration: float) -> void:
	if _motion_tween:
		_motion_tween.kill()
	_update_motion(1.0)
	_motion_tween = create_tween()
	_motion_tween.tween_method(_update_motion, 1.0, 0.0, duration)


func _update_pulse(value: float) -> void:
	_pulse = value
	queue_redraw()


func _update_motion(value: float) -> void:
	_motion = value
	queue_redraw()


func _move_spectrum_point(point: Vector2) -> void:
	_spectrum_displayed = point
	queue_redraw()


func _draw() -> void:
	match exercise:
		&"repair":
			_draw_repair()
		&"meal":
			_draw_meal()
		&"alchemy":
			_draw_spectrum()
		&"ritual":
			_draw_ritual()


func _draw_repair() -> void:
	var center := size * 0.5
	var elapsed := 1.0 - _pulse
	var jolt := sin(elapsed * TAU * 2.5) * 0.09 * _pulse if _fan_test else 0.0
	var marker := center + Vector2(26, 11)
	var origin := center - Vector2(6, 3)
	draw_set_transform(origin, jolt)
	match repair_device:
		&"fan":
			_stamp("repair/diagram_fan_rattle", Vector2.ZERO, Vector2(72, 54))
		&"valve":
			draw_line(Vector2(-34, 4), Vector2(41, 4), METAL_INK, 8)
			draw_line(Vector2(-34, 2), Vector2(41, 2), VELLUM, 3)
			_stamp("repair/fault_pipe_leak", Vector2(5, -5), Vector2(44, 44))
		&"mirror":
			_draw_mirror_diagram()
		_:
			_draw_drive_diagram(origin, jolt)
	draw_set_transform(Vector2.ZERO)
	if not inspected:
		return
	if _completion:
		_draw_wave(marker, _motion, BRASS_SPARK, 8.0, 24.0)
		_draw_sparks(marker, _motion, BRASS_SPARK, 15.0, 6)
		return
	if repair_device == &"fan":
		_stamp("repair/fault_blade_dent", marker, Vector2(30, 30))
	else:
		_stamp("training/repair-pin", marker, Vector2(14, 14))
	if _pulse > 0.0:
		var ink := Color("#a55e34") if _fan_test else METAL_INK
		_draw_wave(marker, _pulse, ink, 11.0, 23.0)
		if _fan_test:
			_draw_sparks(marker, _pulse, Color("#b56436"), 14.0, 5)


func _draw_mirror_diagram() -> void:
	draw_rect(Rect2(-23, -22, 46, 43), METAL_INK, false, 2.0)
	draw_rect(Rect2(-19, -18, 38, 35), METAL_INK.darkened(0.05), false)
	draw_line(Vector2(-15, 10), Vector2(10, -15), Color("#ae9872"), 1.0)
	draw_line(Vector2(-10, 11), Vector2(3, -2), Color("#ae9872"), 1.0)
	draw_polyline(PackedVector2Array([Vector2(-20, 21), Vector2(-30, 30), Vector2(33, 30), Vector2(20, 21)]), METAL_INK, 2.0)
	draw_rect(Rect2(20, 9, 7, 9), METAL_INK)
	draw_rect(Rect2(22, 11, 3, 5), VELLUM)


func _draw_drive_diagram(origin: Vector2, jolt: float) -> void:
	var rotation := (1.0 - _motion) * TAU * 0.70 if _completion else 0.0
	draw_line(Vector2(-34, 17), Vector2(39, 17), METAL_INK, 2.0)
	if repair_device == &"cargo":
		draw_line(Vector2(-32, -20), Vector2(38, -20), METAL_INK, 2.0)
	draw_set_transform(origin + Vector2(-15, -2).rotated(jolt), rotation + jolt)
	_stamp("repair/part_gear", Vector2.ZERO, Vector2(43, 43))
	draw_set_transform(origin + Vector2(20, -2).rotated(jolt), jolt - rotation * 1.5)
	_stamp("repair/part_gear", Vector2.ZERO, Vector2(29, 29), Color("#e3c88f"))


func _draw_meal() -> void:
	if _dish >= 0 and _dish < DISH_ART.size():
		var center := size * 0.5
		var travel := pow(_motion, 2.0) * (5.0 if not _completion else -5.0)
		var plate_size := size * (1.0 + sin(_motion * PI) * 0.09)
		_stamp("meal/" + DISH_ART[_dish], center + Vector2(0, travel), plate_size)
		if _completion:
			_draw_sparks(center, _motion, BRASS_SPARK, 16.0, 6)
			if _dish != 2:
				_draw_meal_steam(center)
	if _seasoning >= 0 and _seasoning < SEASONING_ART.size():
		_stamp("meal/" + SEASONING_ART[_seasoning], size - Vector2(7, 7), Vector2(14, 14))


func _draw_meal_steam(center: Vector2) -> void:
	for stream in 3:
		var rise := fposmod(1.0 - _motion + float(stream) / 3.0, 1.0)
		var curl := center + Vector2((stream - 1) * 8.0 + sin(rise * TAU) * 2.0, -8.0 - rise * 13.0)
		var vapor := Color("#997045")
		vapor.a = sin(rise * PI) * _motion * 0.85
		draw_polyline(PackedVector2Array([curl, curl + Vector2(2, -3), curl + Vector2(0, -6)]), vapor, 1.25, true)


func _draw_spectrum() -> void:
	_stamp("alchemy/color_grid", size * 0.5, size)
	var offsets := Rules.spectrum_offset(_spectrum_target)
	var inside := _spectrum_ready and offsets == Vector2i.ZERO and (
		Rules.spectrum_offset(_spectrum_displayed) == Vector2i.ZERO
	)
	var accent := SPECTRUM_PASS if inside else REACTION_GOLD
	var target := _spectrum_target_rect()
	draw_rect(target, Color(accent, 0.29))

	var point := _spectrum_point(_spectrum_displayed).round()
	var last_cell := size / SPECTRUM_CELL - Vector2.ONE
	var cell := (point / SPECTRUM_CELL).floor().clamp(Vector2.ZERO, last_cell) * SPECTRUM_CELL
	var tint := Color("#f3ffee") if inside else Color("#f1e9ff")
	tint.a = 1.0 if _spectrum_ready else 0.6
	if _spectrum_ready:
		draw_dashed_line(Vector2(point.x, size.y), point, Color(tint, 0.72), 1.0, 2.0)
		draw_dashed_line(Vector2(0.0, point.y), point, Color(tint, 0.72), 1.0, 2.0)
	_stamp("alchemy/color_cell_focus", cell + SPECTRUM_CELL * 0.5, SPECTRUM_CELL, tint)
	draw_rect(target, SPECTRUM_OUTLINE, false, 3.0)
	draw_rect(target, accent, false, 1.0)
	# Keep the marker tip aligned without covering the calibration header.
	var flip_y := -1.0 if point.y < size.y * 0.5 else 1.0
	draw_set_transform(point, 0.0, Vector2(0.72, 0.72 * flip_y))
	_stamp("alchemy/spectrum_marker", Vector2(10.5, 14.0) - SPECTRUM_TIP, Vector2(21, 28), tint)
	draw_set_transform(Vector2.ZERO)
	if _spectrum_ready:
		draw_circle(point, 2.25, SPECTRUM_OUTLINE)
		draw_circle(point, 1.25, tint)
	_draw_spectrum_readout("活性→", _spectrum_target.x, offsets.x, size.x * 0.25)
	_draw_spectrum_readout("调和度↑", _spectrum_target.y, offsets.y, size.x * 0.75)


func _draw_spectrum_readout(axis: String, value: float, offset: int, center_x: float) -> void:
	var status := ""
	var ink := Art.INNER_LIGHT
	if _spectrum_ready:
		match offset:
			-1:
				status = " 偏低"
				ink = SPECTRUM_BELOW
			1:
				status = " 偏高"
				ink = SPECTRUM_ABOVE
			_:
				status = " 合格"
				ink = SPECTRUM_PASS
	var font := get_theme_default_font()
	if not TranslationServer.get_locale().begins_with("en"):
		_draw_centered_text(font, Vector2(center_x, size.y + 8.0),
			"%s %.2f%s" % [axis, value, status], 9, ink)
		return
	_draw_centered_text(font, Vector2(center_x, size.y + 9.0), "%s %.2f" % [tr(axis), value], 9, Art.INNER_LIGHT)
	if not status.is_empty():
		_draw_centered_text(font, Vector2(center_x, size.y + 19.0), tr(status).strip_edges(), 8, ink)


func _spectrum_target_rect() -> Rect2:
	var top_left := _spectrum_point(Vector2(Rules.SPECTRUM_MIN.x, Rules.SPECTRUM_MAX.y))
	var bottom_right := _spectrum_point(Vector2(Rules.SPECTRUM_MAX.x, Rules.SPECTRUM_MIN.y))
	return Rect2(top_left, bottom_right - top_left)


func _spectrum_point(value: Vector2) -> Vector2:
	var axis := Vector2.ONE * SPECTRUM_AXIS_MIN
	var ratio := ((value - axis) / (SPECTRUM_AXIS_MAX - SPECTRUM_AXIS_MIN)).clamp(Vector2.ZERO, Vector2.ONE)
	return Vector2(ratio.x, 1.0 - ratio.y) * size


func _draw_ritual() -> void:
	var center := size * 0.5
	var radius := minf(minf(size.x, size.y) * 0.44, 98.0)
	var track_box := Vector2.ONE * radius * 2.23
	_stamp("rhythm/orbit_track", center, track_box)
	_stamp("rhythm/center_gear", center, Vector2.ONE * radius * 1.06)
	_stamp("rhythm/charge_" + CHARGE_STATES[clampi(ritual_progress, 0, CHARGE_STATES.size() - 1)],
		center, Vector2.ONE * radius * 0.78)

	if ritual_progress < ritual_slots.size():
		var target := TAU * float(ritual_slots[ritual_progress]) / Rules.RITUAL_SLOTS - PI / 2.0
		var window := TAU * Rules.RITUAL_WINDOW
		var guide_color := Color("#e3c88f")
		if ritual_armed:
			guide_color = RUNE_LIT
		elif ritual_failed:
			guide_color = RUNE_MISS
		draw_arc(center, radius, target - window, target + window, 22, guide_color, 4.0, true)

	for slot in Rules.RITUAL_SLOTS:
		var index := ritual_slots.find(slot)
		var direction := _phase_direction(float(slot) / Rules.RITUAL_SLOTS)
		var rune_position := center + direction * radius
		if index < 0:
			_stamp("rhythm/node_idle", rune_position, Vector2.ONE * radius * 0.24, Color(1, 1, 1, 0.42))
			continue
		var state := "node_idle"
		if index < ritual_progress:
			state = "node_perfect" if slot == _rune_pulse_index and _pulse > 0.0 else "node_good"
		elif index == ritual_progress:
			state = "node_miss" if ritual_failed else "node_hover"
		_stamp("rhythm/" + state, rune_position, Vector2.ONE * radius * 0.30,
			Color("#e1d4ff") if index > ritual_progress else Color.WHITE)
		if index < ritual_progress:
			draw_arc(rune_position, radius * 0.105, 0.0, TAU, 18, Color(RUNE_LIT, 0.65), 1.25, true)

	if _pulse > 0.0:
		var rune := center + _phase_direction(float(_rune_pulse_index) / Rules.RITUAL_SLOTS) * radius
		_draw_wave(rune, _pulse, _rune_pulse_color, 8.0, 23.0)
		_draw_sparks(rune, _pulse, _rune_pulse_color, 16.0, 6)
		if ritual_failed:
			_stamp("rhythm/failure_flash_soft", center, track_box, Color(1, 1, 1, _pulse * 0.68))
		else:
			var link := RUNE_LIT
			link.a = _pulse * 0.53
			draw_line(rune, center.lerp(rune, _pulse * 0.8), link, 1.5, true)

	if ritual_running:
		_draw_ritual_trail(center, radius)
		var pointer := center + _phase_direction(ritual_phase) * radius
		var cursor := "orbit_cursor2" if ritual_armed else "orbit_cursor"
		_stamp("rhythm/" + cursor, pointer, Vector2(16, 16))
	if _completion:
		_draw_wave(center, _motion, REACTION_GOLD, radius * 0.36, radius)
		_draw_sparks(center, _motion, RUNE_LIT, radius * 0.76, 12)

	var font := get_theme_default_font()
	var progress_text := "%d / %d" % [ritual_progress, Rules.RUNES]
	_draw_centered_text(font, center + Vector2(0, radius * 0.63), progress_text, 12, VELLUM)
	if ritual_armed:
		_draw_centered_text(font, center + Vector2(0, radius * 0.84), tr("时机已到"), 10, RUNE_LIT)


func _draw_centered_text(font: Font, baseline: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, baseline - Vector2(width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _phase_direction(phase: float) -> Vector2:
	return Vector2.from_angle(TAU * phase - PI / 2.0)


func _draw_ritual_trail(center: Vector2, radius: float) -> void:
	var head := ritual_phase * TAU - PI / 2.0
	for segment in 5:
		var finish := head - float(segment) * 0.10
		var glow := RUNE_LIT if ritual_armed else Color("#85c8d1")
		glow.a = 0.65 - float(segment) * 0.11
		draw_arc(center, radius, finish - 0.10, finish, 4, glow, 2.2, true)


func _draw_wave(center: Vector2, strength: float, tint: Color, first_radius: float, last_radius: float) -> void:
	if strength <= 0.0:
		return
	tint.a *= strength
	draw_arc(center, lerpf(last_radius, first_radius, strength), 0.0, TAU, 32, tint, 1.5, true)


func _draw_sparks(center: Vector2, strength: float, tint: Color, distance: float, count: int) -> void:
	if strength <= 0.0:
		return
	tint.a *= strength
	for index in count:
		var direction := Vector2.from_angle(index * TAU / count + 0.24)
		var travel := lerpf(distance, distance * 0.25, strength) + float(index % 3) * 3.0
		var point := (center + direction * travel).round()
		draw_rect(Rect2(point, Vector2(2, 2 if index % 2 == 0 else 1)), tint)
