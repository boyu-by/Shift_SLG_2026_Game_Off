extends Node2D

const WALK_SPEED := 8.0
const STRIDE_LENGTH := 7.5
const TURN_PAUSE := 0.86
const RAMP_FRACTION := 0.16
const STANDING_COLUMN := 1
const STEP_FRAMES := [STANDING_COLUMN, 0, STANDING_COLUMN, 2]
const SHEET_FLOOR_OFFSET := -21.0

var _elapsed := 0.0
var _pedestrians: Array[Sprite2D] = []
var _walk_origins: Array[Vector2] = []
var _walk_travel: Array[Vector2] = []


func _ready() -> void:
	for person: Sprite2D in get_children():
		_pedestrians.append(person)
		_walk_origins.append(person.position)
		_walk_travel.append(person.get_meta(&"walk_travel", Vector2.ZERO))
		# Every 48-pixel character cell leaves the same three pixels below the feet.
		person.offset.y = SHEET_FLOOR_OFFSET
		person.frame_coords.x = STANDING_COLUMN
		_add_foot_shadow(person)
	_update_pedestrians()


func _process(delta: float) -> void:
	_elapsed += minf(delta, 0.05)
	_update_pedestrians()


func _update_pedestrians() -> void:
	for index in _pedestrians.size():
		var travel := _walk_travel[index]
		if travel.is_zero_approx():
			continue
		var distance := travel.length()
		var walk_duration := distance / WALK_SPEED
		var leg_duration := walk_duration + TURN_PAUSE
		var phase := fposmod(_elapsed + index * 0.81, leg_duration * 2.0)
		var returning := phase >= leg_duration
		var leg_time := phase if not returning else phase - leg_duration
		var progress := _walk_progress(minf(1.0, leg_time / walk_duration))
		var person := _pedestrians[index]
		person.position = _walk_origins[index] + travel * (1.0 - progress if returning else progress)

		var direction := travel if not returning else -travel
		if leg_time > walk_duration + TURN_PAUSE * 0.52:
			direction = -direction
		var column := STANDING_COLUMN
		if leg_time < walk_duration:
			var strides := maxi(1, roundi(distance / STRIDE_LENGTH))
			var step := roundi(progress * strides * STEP_FRAMES.size())
			column = STEP_FRAMES[step % STEP_FRAMES.size()]
		var pose := Vector2i(column, _direction_row(direction))
		if person.frame_coords != pose:
			person.frame_coords = pose


func _walk_progress(time_fraction: float) -> float:
	# Ease only at the ends so the footfalls keep their spacing down the walkway.
	var middle_speed := 1.0 / (1.0 - RAMP_FRACTION)
	if time_fraction < RAMP_FRACTION:
		return middle_speed * time_fraction * time_fraction / (2.0 * RAMP_FRACTION)
	if time_fraction > 1.0 - RAMP_FRACTION:
		var remaining := 1.0 - time_fraction
		return 1.0 - middle_speed * remaining * remaining / (2.0 * RAMP_FRACTION)
	return middle_speed * (time_fraction - RAMP_FRACTION * 0.5)


func _direction_row(direction: Vector2) -> int:
	if direction.y < 0.0:
		return 2 if direction.x < 0.0 else 3
	return 1 if direction.x < 0.0 else 0


func _add_foot_shadow(person: Sprite2D) -> void:
	var footprint := PackedVector2Array()
	for corner in 12:
		footprint.append(Vector2.from_angle(TAU * corner / 12.0) * Vector2(8.0, 2.8))
	var shadow := Polygon2D.new()
	shadow.name = "ContactShadow"
	shadow.polygon = footprint
	shadow.color = Color(0.13, 0.13, 0.17, 0.32)
	shadow.show_behind_parent = true
	person.add_child(shadow)
