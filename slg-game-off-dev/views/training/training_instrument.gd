extends Control

const Art := preload("res://views/ui/ui_art.gd")
const Rules := preload("res://views/training/training_rules.gd")
const VELLUM := Color("#e7d1a7")
const RUNE_LIT := Color("#93ceae")
const RUNE_MISS := Color("#db8d7a")
const DISH_ART: Array[String] = ["stew", "grilled", "cold_salad", "noodle_soup"]
const SEASONING_ART: Array[String] = ["sea_salt", "chili_oil", "aromatic_vinegar", "no_seasoning"]
const CHARGE_STATES: Array[String] = ["empty", "low", "half", "high", "full"]

var exercise: StringName
var inspected := false
var ritual_progress := 0
var ritual_phase := 0.0
var ritual_running := false
var ritual_failed := false
var ritual_armed := false

var _spectrum_target := Vector2.ZERO
var _spectrum_origin := Vector2.ZERO
var _spectrum_displayed := Vector2.ZERO
var _spectrum_ready := false
var _spectrum_tween: Tween
var _dish := -1
var _seasoning := -1
var _pulse := 0.0
var _pulse_tween: Tween
var _rune_pulse_index := 0
var _rune_pulse_color := RUNE_LIT
var _fan_test := false
var _result := ""
var _textures: Dictionary[String, Texture2D] = {}


func show_meal(dish: int, seasoning: int) -> void:
	_dish = dish
	_seasoning = seasoning
	queue_redraw()


func show_spectrum(value: Vector2, ready: bool, animated: bool) -> void:
	_spectrum_ready = ready
	if value == _spectrum_target:
		return
	if _spectrum_tween:
		_spectrum_tween.kill()
	_spectrum_origin = _spectrum_displayed if animated else value
	_spectrum_target = value
	if animated:
		_spectrum_tween = create_tween()
		_spectrum_tween.tween_method(_move_spectrum_point, _spectrum_origin, value, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_move_spectrum_point(value)


func pulse_spectrum() -> void:
	_play_pulse()


func show_result(reaction: String) -> void:
	_result = reaction
	queue_redraw()


func clear_result() -> void:
	_result = ""
	queue_redraw()


func _stamp(key: String, center: Vector2, box: Vector2, tint := Color.WHITE, keep_aspect := true) -> void:
	if not _textures.has(key):
		_textures[key] = Art.texture(key)
	var art := _textures[key]
	var native_size := art.get_size()
	var drawn := native_size * minf(box.x / native_size.x, box.y / native_size.y) if keep_aspect else box
	draw_texture_rect(art, Rect2(center - drawn * 0.5, drawn), false, tint)


func pulse_fan(test: bool) -> void:
	_fan_test = test
	_play_pulse()


func pulse_rune(index: int, succeeded: bool) -> void:
	_rune_pulse_index = index
	_rune_pulse_color = RUNE_LIT if succeeded else RUNE_MISS
	_play_pulse()


func _play_pulse() -> void:
	if _pulse_tween:
		_pulse_tween.kill()
	_update_pulse(1.0)
	_pulse_tween = create_tween()
	_pulse_tween.tween_method(_update_pulse, 1.0, 0.0, 0.30)


func _update_pulse(value: float) -> void:
	_pulse = value
	queue_redraw()


func _move_spectrum_point(point: Vector2) -> void:
	_spectrum_displayed = point
	queue_redraw()


func _draw() -> void:
	match exercise:
		&"repair":
			_draw_fan()
		&"meal":
			_draw_meal()
		&"alchemy":
			_draw_spectrum()
		&"ritual":
			_draw_ritual()


func _draw_fan() -> void:
	var center := size * 0.5
	var art_size := Vector2(minf(size.x * 0.67, 154.0), minf(size.y * 0.73, 118.0))
	var trial_turn := sin((1.0 - _pulse) * TAU * 1.5) * 0.10 * _pulse if _fan_test else 0.0
	draw_set_transform(center - Vector2(7, 4), trial_turn)
	_stamp("repair/diagram_fan_rattle", Vector2.ZERO, art_size)
	draw_set_transform(Vector2.ZERO)
	if inspected:
		_stamp("repair/fault_blade_dent", center + art_size * Vector2(0.47, 0.30), Vector2(36, 36))
		_stamp("repair/fault_pipe_leak", center + art_size * Vector2(-0.55, 0.30), Vector2(25, 25), Color(1, 1, 1, 0.4))
		_stamp("training/repair-pin", center + art_size * Vector2(0.27, 0.42), Vector2(16, 16))
		if _pulse > 0.0:
			var marker := center + art_size * Vector2(0.47, 0.30)
			var highlight := Color("#a55e34")
			highlight.a = _pulse
			draw_arc(marker, lerpf(27.0, 17.0, _pulse), 0.0, TAU, 24, highlight, 1.6, true)


func _draw_meal() -> void:
	if _dish >= 0 and _dish < DISH_ART.size():
		_stamp("meal/" + DISH_ART[_dish], size * 0.5, size)
	if _seasoning >= 0 and _seasoning < SEASONING_ART.size():
		_stamp("meal/" + SEASONING_ART[_seasoning], size - Vector2(7, 7), Vector2(14, 14))


func _draw_spectrum() -> void:
	_stamp("alchemy/spectrum_track", size * 0.5, size, Color.WHITE, false)
	var blend := clampf((_spectrum_displayed.x + 1.0) * 0.5, 0.0, 1.0)
	var position_on_track := Vector2(lerpf(14.0, size.x - 14.0, blend), size.y * 0.5)
	var tint := Color.WHITE.lerp(Color("#bba5e6"), clampf(-_spectrum_displayed.y * 0.65, 0.0, 1.0))
	if not _spectrum_ready:
		tint.a = 0.6
	var marker_size := 21.0 + 5.0 * _pulse
	_stamp("alchemy/spectrum_marker", position_on_track, Vector2.ONE * marker_size, tint)
	if not _result.is_empty():
		_stamp("alchemy/" + _result, size + Vector2(17, -12), Vector2(28, 28))


func _draw_ritual() -> void:
	var center := size * 0.5
	var radius := minf(minf(size.x, size.y) * 0.44, 98.0)
	var track_box := Vector2.ONE * radius * 2.23
	_stamp("rhythm/orbit_track", center, track_box)
	_stamp("rhythm/center_gear", center, Vector2.ONE * radius * 1.06)
	_stamp("rhythm/charge_" + CHARGE_STATES[clampi(ritual_progress, 0, CHARGE_STATES.size() - 1)],
		center, Vector2.ONE * radius * 0.78)

	if ritual_progress < Rules.RUNES:
		var target := TAU * float(ritual_progress) / Rules.RUNES - PI / 2.0
		var window := TAU * Rules.RITUAL_WINDOW
		var guide_color := Color("#e3c88f")
		if ritual_armed:
			guide_color = RUNE_LIT
		elif ritual_failed:
			guide_color = RUNE_MISS
		draw_arc(center, radius, target - window, target + window, 22, guide_color, 4.0, true)

	for index in range(Rules.RUNES):
		var dormant := center + _phase_direction((float(index) + 0.5) / Rules.RUNES) * radius
		_stamp("rhythm/node_idle", dormant, Vector2.ONE * radius * 0.25, Color(1, 1, 1, 0.48))
		var direction := _phase_direction(float(index) / Rules.RUNES)
		var rune_position := center + direction * radius
		var state := "node_idle"
		if index < ritual_progress:
			state = "node_perfect" if index == _rune_pulse_index and _pulse > 0.0 else "node_good"
		elif index == ritual_progress:
			state = "node_miss" if ritual_failed else "node_hover"
		_stamp("rhythm/" + state, rune_position, Vector2.ONE * radius * 0.30)

	if _pulse > 0.0:
		var rune := center + _phase_direction(float(_rune_pulse_index) / Rules.RUNES) * radius
		var flash := _rune_pulse_color
		flash.a = _pulse
		draw_arc(rune, lerpf(17.0, 8.0, _pulse), 0.0, TAU, 32, flash, 1.8, true)
		if ritual_failed:
			var state := "failure_flash_peak" if _pulse > 0.48 else "failure_flash_soft"
			_stamp("rhythm/" + state, center, track_box, Color(1, 1, 1, _pulse))

	if ritual_running:
		var from := (ritual_phase - 0.032) * TAU - PI / 2.0
		var to := ritual_phase * TAU - PI / 2.0
		draw_arc(center, radius, from, to, 10, Color("#85c8d1"), 2.0, true)
		var pointer := center + _phase_direction(ritual_phase) * radius
		var cursor := "orbit_cursor2" if ritual_armed else "orbit_cursor"
		_stamp("rhythm/" + cursor, pointer, Vector2(16, 16))

	var font := get_theme_default_font()
	var progress_text := "%d / %d" % [ritual_progress, Rules.RUNES]
	_draw_centered_text(font, center + Vector2(0, radius * 0.63), progress_text, 12, VELLUM)
	if ritual_armed:
		_draw_centered_text(font, center + Vector2(0, radius * 0.84), "时机已到", 10, RUNE_LIT)


func _draw_centered_text(font: Font, baseline: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, baseline - Vector2(width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _phase_direction(phase: float) -> Vector2:
	return Vector2.from_angle(TAU * phase - PI / 2.0)
