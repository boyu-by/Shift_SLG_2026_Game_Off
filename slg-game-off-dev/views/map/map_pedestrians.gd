extends Node2D

const WALK_SPEED := 6.4
const WALK_PAUSE := 0.8

var _elapsed := 0.0
var _pedestrians: Array[Sprite2D] = []
var _walk_origins: Array[Vector2] = []
var _walk_travel: Array[Vector2] = []


func _ready() -> void:
	for person: Sprite2D in get_children():
		_pedestrians.append(person)
		_walk_origins.append(person.position)
		_walk_travel.append(person.get_meta(&"walk_travel", Vector2.ZERO))
		_add_foot_shadow(person)


func _process(delta: float) -> void:
	_elapsed += delta
	for index in _pedestrians.size():
		var travel := _walk_travel[index]
		if travel.is_zero_approx():
			continue
		var person := _pedestrians[index]
		var distance := travel.length()
		var walk_time := distance / WALK_SPEED
		var leg := walk_time + WALK_PAUSE
		var phase := fposmod(_elapsed + index * 1.16, leg * 2.0)
		var toward_end := phase < leg
		var walking_time := phase if toward_end else phase - leg
		var fraction := clampf(walking_time / walk_time, 0.0, 1.0)
		var progress := smoothstep(0.0, 1.0, fraction)
		person.position = _walk_origins[index] + travel * (progress if toward_end else 1.0 - progress)
		var footfall := absf(sin(progress * distance * 0.89))
		person.offset.y = -footfall * sin(fraction * PI) * 1.15
		person.flip_h = toward_end == (travel.x > 0.0)


func _add_foot_shadow(person: Sprite2D) -> void:
	var feet := person.get_rect().end.y - 1.0
	var half_width := clampf(person.get_rect().size.x * 0.43, 6.0, 8.0)
	var footprint := PackedVector2Array()
	for corner in 12:
		var point := Vector2.from_angle(TAU * corner / 12.0) * Vector2(half_width, 2.8)
		footprint.append(point + Vector2(0.0, feet))
	var shadow := Polygon2D.new()
	shadow.name = "ContactShadow"
	shadow.polygon = footprint
	shadow.color = Color(0.13, 0.13, 0.17, 0.28)
	shadow.show_behind_parent = true
	person.add_child(shadow)
