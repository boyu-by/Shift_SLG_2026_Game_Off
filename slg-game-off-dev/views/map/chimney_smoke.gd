extends Node2D

const PUFF_COUNT := 7
const EMISSION_INTERVAL := 0.41
const LIFETIME := PUFF_COUNT * EMISSION_INTERVAL
const PUFF_POINTS := [
	Vector2(-4, -1), Vector2(-3, -1), Vector2(-3, -3), Vector2(-1, -3),
	Vector2(-1, -4), Vector2(2, -4), Vector2(2, -3), Vector2(3, -3),
	Vector2(3, -1), Vector2(4, -1), Vector2(4, 1), Vector2(3, 1),
	Vector2(3, 2), Vector2(1, 2), Vector2(1, 3), Vector2(-2, 3),
	Vector2(-2, 2), Vector2(-4, 2),
]

@export var inner := false

var _clock := 0.0
var _wind := 0.4
var _wind_target := 0.4
var _puff := PackedVector2Array(PUFF_POINTS)


func _ready() -> void:
	_clock = 0.73 if inner else 0.0


func set_wind(strength: float) -> void:
	_wind_target = strength


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock = fposmod(_clock + minf(delta, 0.05), LIFETIME * 64.0)
	_wind = lerpf(_wind, _wind_target, 1.0 - exp(-delta * 3.2))
	queue_redraw()


func _draw() -> void:
	var shade := Color("#8b96cd") if inner else Color("#b6b3b5")
	var light := Color("#eaf6ff") if inner else Color("#fcf3de")
	var latest := floori(_clock / EMISSION_INTERVAL)
	for offset in range(PUFF_COUNT - 1, -1, -1):
		var emission := latest - offset
		var age := (_clock - emission * EMISSION_INTERVAL) / LIFETIME
		var opacity := smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.42, 1.0, age))
		var seed := float(posmod(emission, 8))
		var swing := sin(age * TAU * 1.14 + seed) * age
		var bend := age * age * lerpf(12.0, 31.0, _wind)
		var center := Vector2(-bend + swing * 2.8, -age * (18.0 if inner else 21.0) + swing)
		var width := lerpf(0.32, 1.48 if inner else 1.59, age)
		var height := lerpf(0.39, 1.14, age)
		draw_set_transform(center + Vector2(-0.75, 0.75), 0.0, Vector2(width * 1.30, height * 1.25))
		draw_colored_polygon(_puff, Color(shade, opacity * 0.49))
		draw_set_transform(center, 0.0, Vector2(width, height))
		draw_colored_polygon(_puff, Color(light, opacity * 0.72))
	draw_set_transform(Vector2.ZERO)
