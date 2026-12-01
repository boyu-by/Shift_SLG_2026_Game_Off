extends Node2D

const WALK_SPEED := 6.4
const WALK_PAUSE := 0.8
const STEP_FRAMES := [1, 0, 1, 2]
const STEP_PIXELS := 1.8
const STANDING_COLUMN := 1

var _elapsed := 0.0
var _pedestrians: Array[Sprite2D] = []
var _walk_origins: Array[Vector2] = []
var _walk_travel: Array[Vector2] = []
var _ground_offsets: Array[PackedFloat32Array] = []


func _ready() -> void:
	for person: Sprite2D in get_children():
		_pedestrians.append(person)
		_walk_origins.append(person.position)
		_walk_travel.append(person.get_meta(&"walk_travel", Vector2.ZERO))
		_ground_offsets.append(_frame_ground_offsets(person))
		_add_foot_shadow(person)
		_set_pose(person, _pedestrians.size() - 1, person.frame_coords.y, STANDING_COLUMN)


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
		var column := STANDING_COLUMN
		if fraction < 1.0:
			column = STEP_FRAMES[floori(progress * distance / STEP_PIXELS) % STEP_FRAMES.size()]
		_set_pose(person, index, _direction_row(person, travel if toward_end else -travel), column)


func _direction_row(person: Sprite2D, direction: Vector2) -> int:
	if direction.y < 0.0:
		var back_rows: Vector2i = person.get_meta(&"back_rows", Vector2i(2, 3))
		return back_rows.x if direction.x < 0.0 else back_rows.y
	return 1 if direction.x < 0.0 else 0


func _set_pose(person: Sprite2D, index: int, row: int, column: int) -> void:
	var frame := row * person.hframes + column
	if person.frame != frame:
		person.frame = frame
	var floor_offset: float = _ground_offsets[index][frame]
	if not is_equal_approx(person.offset.y, floor_offset):
		person.offset.y = floor_offset


func _frame_ground_offsets(person: Sprite2D) -> PackedFloat32Array:
	var sheet := person.texture.get_image()
	var frame_size := Vector2i(sheet.get_size()) / Vector2i(person.hframes, person.vframes)
	var offsets := PackedFloat32Array()
	for row in person.vframes:
		for column in person.hframes:
			var frame_rect := Rect2i(Vector2i(column, row) * frame_size, frame_size)
			var frame := sheet.get_region(frame_rect)
			offsets.append(frame_size.y * 0.5 - frame.get_used_rect().end.y)
	return offsets


func _add_foot_shadow(person: Sprite2D) -> void:
	var footprint := PackedVector2Array()
	for corner in 12:
		footprint.append(Vector2.from_angle(TAU * corner / 12.0) * Vector2(9.0, 3.2))
	var shadow := Polygon2D.new()
	shadow.name = "ContactShadow"
	shadow.polygon = footprint
	shadow.color = Color(0.13, 0.13, 0.17, 0.28)
	shadow.show_behind_parent = true
	person.add_child(shadow)
