extends Node2D

const LIGHT_SHADER := preload("res://views/story/cinema_light.gdshader")
const SURFACE := preload("res://assets/art/story/tower_plaza_surface.png")
const INNER := preload("res://assets/art/story/tower_plaza_inner.png")
const POLICE := preload("res://assets/art/characters/chapter1_surface_police_pixel.png")
const OPERATOR := preload("res://assets/art/characters/chapter1_surface_operator_pixel.png")
const DETECTIVE := preload("res://assets/art/characters/chapter1_inner_police_pixel.png")
const APPRENTICE := preload("res://assets/art/characters/chapter1_inner_operator_pixel.png")
const WIFE := preload("res://assets/art/characters/chapter3_surface_wife_pixel.png")
const HUSBAND := preload("res://assets/art/characters/chapter3_inner_husband_pixel.png")
const CLOCK := Vector2(318, 18)
const LENS_POINTS := [
	Vector2(-14, -13), Vector2(-9, -22), Vector2(10, -22), Vector2(16, -15),
	Vector2(15, 11), Vector2(9, 17), Vector2(-10, 17), Vector2(-15, 11),
]

var _backdrop: Sprite2D
var _effects: Node2D
var _first: Sprite2D
var _second: Sprite2D
var _mirror: Node2D
var _projection: Sprite2D
var _light: ShaderMaterial
var _lens := PackedVector2Array(LENS_POINTS)
var _time := 0.0
var _inner := false
var _couple := false
var _configured := false


func set_view(inner: bool, couple: bool) -> void:
	if _configured and _inner == inner and _couple == couple:
		return
	if not _configured:
		_build_view()
		_configured = true
	_inner = inner
	_couple = couple
	_time = 0.0
	_backdrop.texture = INNER if inner else SURFACE
	_first.texture = (HUSBAND if inner else WIFE) if couple else (DETECTIVE if inner else POLICE)
	_first.position = Vector2(301, 205) if couple else Vector2(282, 205)
	_first.scale = Vector2.ONE * 1.28
	_first.frame = 1
	_second.texture = APPRENTICE if inner else OPERATOR
	_second.visible = not couple
	_mirror.visible = couple
	_projection.texture = WIFE if inner else HUSBAND
	_light.set_shader_parameter(&"focus", Vector2(0.49, 0.49) if couple else Vector2(0.50, 0.38))
	_light.set_shader_parameter(&"key_light", Color("#91b1ec") if inner else Color("#ffca97"))
	_light.set_shader_parameter(&"fill_light", Color("#ffd59c") if inner else Color("#a4a1df"))
	_light.set_shader_parameter(&"key_origin", Vector2(0.46, 0.39))
	_light.set_shader_parameter(&"fill_origin", Vector2(0.50, 0.06))
	_light.set_shader_parameter(&"edge_strength", 0.28)
	_process(0.0)


func _build_view() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 4
	_backdrop = Sprite2D.new()
	_backdrop.centered = false
	add_child(_backdrop)
	_effects = Node2D.new()
	_effects.draw.connect(_draw_plaza)
	add_child(_effects)
	_first = _make_actor(self, Vector2(282, 205), 1.28)
	_second = _make_actor(self, Vector2(353, 202), 1.24)
	_second.frame = 4
	_mirror = Node2D.new()
	_mirror.position = Vector2(319, 182)
	_mirror.scale = Vector2.ONE * 0.78
	_mirror.draw.connect(_draw_mirror)
	add_child(_mirror)
	_projection = _make_actor(_mirror, Vector2(0, 11), 0.67)
	_projection.frame = 4
	var tone := ColorRect.new()
	tone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tone.size = Vector2(640, 360)
	_light = ShaderMaterial.new()
	_light.shader = LIGHT_SHADER
	tone.material = _light
	add_child(tone)


func _process(delta: float) -> void:
	if not _configured or not is_visible_in_tree():
		return
	_time += delta
	var resonance := _resonance()
	_light.set_shader_parameter(&"elapsed", _time)
	_light.set_shader_parameter(&"stability", 0.66 if _couple else 0.22)
	_light.set_shader_parameter(&"fill_strength", 0.10 + 0.16 * resonance)
	_light.set_shader_parameter(&"key_strength", 0.15 if _couple else 0.12)
	if _couple:
		var ripple := sin(_time * 1.6)
		_mirror.rotation = 0.16 + ripple * 0.029
		_projection.self_modulate = Color(0.71, 0.86, 1.0, 0.70 + ripple * 0.06)
		_projection.position.x = roundf(sin(_time * 1.83))
		_mirror.queue_redraw()
	_effects.queue_redraw()


func _draw_plaza() -> void:
	_draw_shadow(_first.position, 14.0)
	if not _couple:
		_draw_shadow(_second.position, 14.0)
	var resonance := _resonance()
	var accent := Color("#ffbc77") if _inner else Color("#a89cfe")
	var clock_light := accent
	clock_light.a = 0.09 * resonance
	_effects.draw_circle(CLOCK, 20.0, clock_light)
	for echo in 2:
		var sweep := fposmod(_time + 3.3 - echo * 0.52, 4.1) / 1.35
		if sweep < 1.0:
			var radius := lerpf(21.0, 115.0, sweep)
			var tone := accent
			tone.a = (1.0 - sweep) * sin(sweep * PI) * (0.19 if _couple else 0.25)
			_effects.draw_arc(CLOCK, radius, 0.05, 3.05, 30, tone, 1.0, true)
	for index in 17:
		var time := _time * (0.43 + float(index % 3) * 0.03) + float(index) * 0.79
		var at := Vector2(
			fposmod(38.0 + index * 133.0 + time * 11.0, 664.0) - 12.0,
			193.0 - fposmod(index * 31.0 + time * 9.0, 164.0)
		).round()
		var color := accent if index % 3 > 0 else Color("#ffe4bd")
		color.a = pow(0.5 + 0.5 * sin(time * 3.2), 4.0) * (0.25 + 0.19 * resonance)
		_effects.draw_rect(Rect2(at, Vector2(1, 2) if index % 5 == 0 else Vector2.ONE), color)


func _draw_shadow(at: Vector2, size: float) -> void:
	_effects.draw_set_transform(at - Vector2(0, 3), 0.0, Vector2(1.0, 0.27))
	_effects.draw_circle(Vector2.ZERO, size, Color(0.10, 0.08, 0.16, 0.31))
	_effects.draw_set_transform(Vector2.ZERO)


func _draw_mirror() -> void:
	var metal := Color("#a87e4e") if not _inner else Color("#8171a0")
	var light := Color("#efc68b") if not _inner else Color("#bdafd5")
	var dark := metal.darkened(0.43)
	_mirror.draw_line(Vector2(-1, 13), Vector2(-5, 23), dark, 6.0)
	_mirror.draw_line(Vector2(-2, 14), Vector2(-6, 22), metal, 3.0)
	_mirror.draw_colored_polygon(_lens, dark)
	_mirror.draw_polyline(PackedVector2Array([_lens[7], _lens[0], _lens[1], _lens[2], _lens[3]]), light, 1.8)
	_mirror.draw_polyline(PackedVector2Array([_lens[3], _lens[4], _lens[5], _lens[6], _lens[7]]), metal, 1.8)
	_mirror.draw_set_transform(Vector2(0, -1), 0.0, Vector2(0.82, 0.88))
	_mirror.draw_colored_polygon(_lens, Color("#31516c"))
	var gleam := Color(0.61, 0.85, 0.97, 0.26 + _resonance() * 0.19)
	_mirror.draw_line(Vector2(-11, -13), Vector2(6, -18), gleam, 1.0, true)
	_mirror.draw_line(Vector2(-10, 13), Vector2(8, 6), gleam, 1.0)
	_mirror.draw_set_transform(Vector2.ZERO)


func _resonance() -> float:
	var time := fposmod(_time + 0.5, 4.1)
	return (1.0 - smoothstep(0.06, 1.65, time)) * smoothstep(0.0, 0.06, time)


func _make_actor(parent: Node2D, at: Vector2, zoom: float) -> Sprite2D:
	var actor := Sprite2D.new()
	actor.hframes = 3
	actor.vframes = 4
	actor.frame = 1
	actor.position = at
	actor.offset = Vector2(0, -22)
	actor.scale = Vector2.ONE * zoom
	parent.add_child(actor)
	return actor
