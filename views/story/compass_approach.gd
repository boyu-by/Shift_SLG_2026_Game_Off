extends Node2D

const WALK_SHEET := preload("res://assets/art/story/protagonist_walk.png")
const IndoorNavigation := preload("res://views/facilities/indoor_navigation.gd")
const CYCLE := [0, 1, 2, 1]
const CORE_POSITION := Vector2(320, 192)
const FLOOR_START := Vector2(338, 307)
const STAIR_ENTRY := Vector2(354, 296)
const STAIRS := [
	Vector2(364, 288), Vector2(371, 278), Vector2(376, 267),
	Vector2(374, 257), Vector2(368, 246), Vector2(365, 234),
	Vector2(356, 223), Vector2(346, 215), Vector2(322, 211),
]
const GOLD := Color("#ffc483")
const VIOLET := Color("#baa6ff")

var _actor: Sprite2D
var _walk_path := Curve2D.new()
var _navigation: IndoorNavigation
var _turn := 0.0
var _phase_time := 0.0
var _inner := false
var _beat := -1


static func play(canvas: Node, inner: bool) -> void:
	if not is_instance_valid(canvas) or not canvas.is_inside_tree():
		return
	var shot := new()
	shot.name = "CompassBearer"
	shot._inner = inner
	shot._navigation = canvas.get_parent().get_node_or_null("IndoorNavigation") as IndoorNavigation
	canvas.add_child(shot)
	shot._setup_walk()
	var motion := shot.create_tween()
	motion.tween_method(shot._set_walk, 0.0, 1.0, 1.65)
	motion.tween_property(shot._actor, "frame", 4, 0.05)
	motion.tween_method(shot._set_turn, 0.0, 1.0, 0.22)
	motion.tween_property(shot, "modulate:a", 0.0, 0.20)
	await motion.finished
	shot.queue_free()


static func show_sacrifice_line(canvas: Node, index: int, inner: bool) -> void:
	if index < 8 or not is_instance_valid(canvas) or not canvas.is_inside_tree():
		return
	var shot = canvas.get_node_or_null("CompassCoreEffect")
	if shot == null:
		shot = new()
		shot.name = "CompassCoreEffect"
		shot.z_index = 3
		shot._inner = inner
		canvas.add_child(shot)
	if shot._beat != index:
		# The settling beat gets its own time, while consecutive rising beats stay continuous.
		if shot._beat < 0 or (shot._beat < 13 and index >= 13):
			shot._phase_time = 0.0
		shot._beat = index


func _setup_walk() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_walk_path.add_point(FLOOR_START)
	if _navigation != null:
		for point in _navigation.find_route(FLOOR_START, STAIR_ENTRY):
			_walk_path.add_point(point)
	else:
		_walk_path.add_point(STAIR_ENTRY)
	# The stair climbs to another floor, outside the ambient walkers' ground grid.
	for point: Vector2 in STAIRS:
		_walk_path.add_point(point)
	_actor = Sprite2D.new()
	_actor.texture = WALK_SHEET
	_actor.hframes = 3
	_actor.vframes = 2
	_actor.frame = 4
	_actor.flip_h = true
	_actor.modulate = Color("#e1dcef") if _inner else Color.WHITE
	_actor.offset = Vector2(0, -11)
	_actor.scale = Vector2.ONE * 1.55
	add_child(_actor)
	_set_walk(0.0)


func _process(delta: float) -> void:
	if _beat >= 8 and (_beat < 13 or _phase_time < 1.3):
		_phase_time += delta
		queue_redraw()


func _set_walk(progress: float) -> void:
	var distance := progress * _walk_path.get_baked_length()
	var feet := _walk_path.sample_baked(distance)
	var next := _walk_path.sample_baked(distance + 2.0)
	if absf(next.x - feet.x) > 0.25:
		_actor.flip_h = next.x < feet.x
	_actor.position = feet.round()
	if _navigation != null:
		z_index = _navigation.draw_depth(feet.y)
	_actor.frame = 3 + CYCLE[int(progress * 15.0) % CYCLE.size()]
	queue_redraw()


func _set_turn(progress: float) -> void:
	_turn = progress
	queue_redraw()


func _draw() -> void:
	if _beat >= 8:
		_draw_core()
	elif _actor != null:
		_draw_walk()


func _draw_walk() -> void:
	draw_set_transform(_actor.position - Vector2(0, 3), 0.0, Vector2(1.0, 0.29))
	draw_circle(Vector2.ZERO, 10.0, Color(0.10, 0.08, 0.17, 0.54))
	draw_set_transform(Vector2.ZERO)
	var key := VIOLET if _inner else GOLD
	var light := 0.08 + 0.31 * _turn
	var position_at := _actor.position - Vector2(5, 16)
	_draw_aura(position_at, lerpf(7.0, 15.0, _turn), key, light)
	var band := Color("#7d4b3c").lerp(key, 0.43)
	draw_rect(Rect2(position_at - Vector2(2, 2), Vector2(5, 5)), band)
	draw_rect(Rect2(position_at, Vector2(2, 2)), key)


func _draw_core() -> void:
	var energy := 0.0
	if _beat < 13:
		energy = (0.57 + 0.13 * sin(_phase_time * 9.0)) * smoothstep(0.0, 0.45, _phase_time)
	else:
		energy = lerpf(0.57, 0.07, smoothstep(0.12, 0.95, _phase_time))
	var light := VIOLET.lerp(GOLD, 0.48 + 0.33 * sin(_phase_time * 2.0)) if _beat < 13 else GOLD
	_draw_aura(CORE_POSITION, 53.0, light, energy)
	_draw_aura(CORE_POSITION, 15.0, light, energy * 0.54)
	var plate := Color("#8d6942").lerp(Color("#f4dca9"), energy * 0.88)
	draw_circle(CORE_POSITION, 6.5, Color("#312541"), false, 1.0, true)
	draw_circle(CORE_POSITION, 5.3, plate, true, -1.0, true)
	draw_circle(CORE_POSITION, 3.2, Color("#27263c"), true, -1.0, true)
	var needle := fmod(_phase_time * 12.0, TAU) if _beat < 13 else -PI * 0.33
	draw_line(CORE_POSITION - Vector2.from_angle(needle) * 2.0,
		CORE_POSITION + Vector2.from_angle(needle) * 3.4, Color("#fff0b7"), 1.0, true)
	for index in 22:
		var time := _phase_time * (0.6 + float(index % 4) * 0.13) + index * 0.19
		var pull := fposmod(time, 1.8) / 1.8
		var angle := (index % 9) * 0.68 + _phase_time + pull * 2.2
		var radius := 7.0 + 49.0 * (1.0 - pull)
		var spark := CORE_POSITION + (Vector2.from_angle(angle) * radius * Vector2(1.0, 0.72)).round()
		var gleam := VIOLET if index % 2 == 0 else GOLD
		gleam.a = sin(PI * pull) * energy * 0.86
		draw_rect(Rect2(spark, Vector2(1.0, 2.0) if index % 3 == 0 else Vector2.ONE), gleam)
	draw_set_transform(CORE_POSITION, 0.0, Vector2(1.0, 0.56))
	for index in 2:
		var pulse := fposmod(_phase_time * 0.75 + index * 0.46, 1.0)
		var rim := light
		rim.a = energy * sin(PI * pulse) * 0.48
		draw_arc(Vector2.ZERO, lerpf(12.0, 79.0, pulse), 0.0, TAU, 40, rim, 1.0, true)
	draw_set_transform(Vector2.ZERO)
	if _beat >= 9:
		_draw_clock_echoes()


func _draw_clock_echoes() -> void:
	var settle := smoothstep(0.0, 0.95, _phase_time) if _beat >= 13 else 0.0
	for index in 2:
		var center := Vector2(289, 82) if index == 0 else Vector2(351, 89)
		var tint := GOLD if (index == 0) == _inner else VIOLET
		tint.a = 0.26 * (1.0 - settle)
		var direction := -1.0 if index == 0 else 1.0
		var uneven := direction * (0.9 + sin(_phase_time * (2.2 + float(index))) * 1.1)
		var angle := lerpf(uneven, -0.74, settle)
		draw_arc(center, 10.0, 0.0, TAU, 21, tint, 1.0, true)
		draw_line(center, center + Vector2.from_angle(angle) * 8.0, tint, 1.0, true)


func _draw_aura(center: Vector2, radius: float, tint: Color, intensity: float) -> void:
	var band := tint
	band.a = intensity / 8.0
	for edge in 8:
		draw_circle(center, radius * (1.0 - edge * 0.105), band)
