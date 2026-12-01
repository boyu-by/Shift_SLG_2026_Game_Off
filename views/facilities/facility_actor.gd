class_name FacilityActor
extends SpriteHotspot

const IndoorNavigation := preload("res://views/facilities/indoor_navigation.gd")

@export var patrol_offsets := PackedVector2Array()
@export_range(8.0, 70.0, 1.0) var patrol_speed := 23.0
@export_range(0.0, 3.0, 0.05) var patrol_start_delay := 0.35
@export var decorative := false

const STOP_SECONDS := 0.52
const STEP_SECONDS := 0.13
const FOOT_ANCHOR := Vector2(0.5, 45.0 / 48.0)
const ACTOR_SIZE := 44.0
const MIN_WALK_DISTANCE := 3.0

var _atlas: AtlasTexture
var _pose_cache: Dictionary[Vector2i, Dictionary] = {}
var _front_directions := Vector2i(1, 0)
var _back_directions := Vector2i(2, 3)
var _directions_in_columns := false
var _walk_cycle: PackedInt32Array
var _standing_frame := 0
var _direction := 0
var _faces_left := false
var _shown_cell := Vector2i(-1, -1)
var _origin := Vector2.ZERO
var _walk_position := Vector2.ZERO
var _waypoint := 0
var _wait := 0.0
var _stride := 0.0
var _navigation: IndoorNavigation
var _route := PackedVector2Array()
var _route_index := 0
var _cinematic := false
var _cinematic_speed := 92.0
var _look_at := Vector2.ZERO
var _pose_locked := false


func _ready() -> void:
	var starting_feet := _feet_at(position)
	size = Vector2.ONE * ACTOR_SIZE
	position = position_for_feet(starting_feet)
	super._ready()
	var shadow := Node2D.new()
	shadow.name = "ContactShadow"
	shadow.position = size * FOOT_ANCHOR - Vector2(0.0, 0.5)
	shadow.scale.y = 0.34
	shadow.show_behind_parent = true
	add_child(shadow)
	shadow.draw.connect(func() -> void:
		shadow.draw_circle(Vector2.ZERO, ACTOR_SIZE * 0.15, Color(0.08, 0.055, 0.09, 0.38))
	)
	if decorative:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_clickable(false)
	_atlas = texture as AtlasTexture
	if _atlas != null and _atlas.has_meta(&"facing_rows"):
		_prepare_frames()
	var ancestor := get_parent()
	while ancestor != null and _navigation == null:
		_navigation = ancestor.get_node_or_null("IndoorNavigation") as IndoorNavigation
		ancestor = ancestor.get_parent()
	visibility_changed.connect(_refresh_processing)
	set_patrol(position, patrol_offsets)


func set_patrol(origin: Vector2, offsets: PackedVector2Array) -> void:
	_cinematic = false
	_pose_locked = false
	_route.clear()
	patrol_offsets = offsets
	_origin = origin
	_waypoint = 1 if not offsets.is_empty() and offsets[0] == Vector2.ZERO else 0
	_wait = patrol_start_delay
	_stride = 0.0
	var feet := _feet_at(origin)
	if _navigation != null:
		feet = _navigation.nearest_floor(feet)
	_place_feet(feet)
	_refresh_processing()


func move_patrol_to(origin: Vector2, offsets: PackedVector2Array) -> void:
	_pose_locked = false
	patrol_offsets = offsets
	_origin = origin
	_waypoint = 1 if not offsets.is_empty() and offsets[0] == Vector2.ZERO else 0
	_begin_cinematic(origin)


func walk_cinematic_to(destination: Vector2) -> void:
	patrol_offsets.clear()
	_begin_cinematic(destination)


func approach_and_face(feet: Vector2, target: Vector2) -> void:
	_pose_locked = true
	_look_at = target
	walk_cinematic_to(position_for_feet(feet))
	if not _cinematic:
		face_target()


func stand_at_facing(feet: Vector2, target: Vector2) -> void:
	set_patrol(position_for_feet(feet), PackedVector2Array())
	_pose_locked = true
	_look_at = target
	face_target()


func is_walking_cinematically() -> bool:
	return _cinematic


func position_for_feet(feet: Vector2) -> Vector2:
	return feet - _feet_at(Vector2.ZERO)


func _begin_cinematic(destination: Vector2) -> void:
	_route = _route_to(destination)
	_route_index = 0
	_stride = 0.0
	_cinematic = not _route.is_empty()
	var total_distance := 0.0
	var previous := _walk_position
	for point in _route:
		total_distance += previous.distance_to(point)
		previous = point
	_cinematic_speed = clampf(total_distance / 1.75, 44.0, 100.0)
	_refresh_processing()


func _refresh_processing() -> void:
	var visible_here := is_visible_in_tree()
	if not visible_here:
		_cinematic = false
		_route.clear()
	set_process(visible_here and (_cinematic or patrol_offsets.size() > 1))
	if not visible_here:
		_show_frame(_standing_frame)


func _process(delta: float) -> void:
	if not _cinematic:
		if _hovered or _pressed:
			_show_frame(_standing_frame)
			return
		if UIManager.has_modal() or SceneRouter.is_changing_scene():
			_show_frame(_standing_frame)
			return
		if _wait > 0.0:
			_wait -= delta
			return
		if _route.is_empty():
			_route = _route_to(_origin + patrol_offsets[_waypoint])
			_route_index = 0
			if _route.is_empty():
				_finish_route()
				return
	var speed := _cinematic_speed if _cinematic else patrol_speed
	var distance := speed * delta
	var previous := _walk_position
	# Carry remaining movement through path corners instead of pausing at each waypoint.
	while distance > 0.0 and _route_index < _route.size():
		var target := _route[_route_index]
		var segment := _walk_position.distance_to(target)
		if segment > distance:
			_place_feet(_walk_position.move_toward(target, distance))
			break
		_place_feet(target)
		distance -= segment
		_route_index += 1
	if _route_index == _route.size():
		_finish_route()
		return
	_face_vector(_walk_position - previous)
	if not _walk_cycle.is_empty():
		_stride += delta
		_show_frame(_walk_cycle[int(_stride / STEP_SECONDS) % _walk_cycle.size()])


func _finish_route() -> void:
	_route.clear()
	if _cinematic:
		_cinematic = false
		if _pose_locked:
			face_target()
		_refresh_processing()
	else:
		_waypoint = (_waypoint + 1) % patrol_offsets.size()
	_wait = STOP_SECONDS
	_stride = 0.0
	_show_frame(_standing_frame)


func _route_to(destination: Vector2) -> PackedVector2Array:
	var feet := _feet_at(destination)
	if _navigation != null:
		var route := _navigation.find_route(_walk_position, feet)
		if not route.is_empty() and route[-1].distance_to(_walk_position) >= MIN_WALK_DISTANCE:
			return route
		return PackedVector2Array()
	return PackedVector2Array([feet]) if _walk_position.distance_to(feet) >= MIN_WALK_DISTANCE else PackedVector2Array()


func _feet_at(origin: Vector2) -> Vector2:
	return origin + size * FOOT_ANCHOR


func _place_feet(feet: Vector2) -> void:
	_walk_position = feet
	position = position_for_feet(feet).round()
	if _navigation != null:
		z_index = _navigation.draw_depth(feet.y)


func _has_point(point: Vector2) -> bool:
	if not super._has_point(point):
		return false
	return _navigation == null or not _navigation.is_occluded(get_global_transform() * point, _walk_position.y)


func _rebuild_hotspot_mask() -> void:
	if not decorative:
		super._rebuild_hotspot_mask()


func _prepare_frames() -> void:
	_front_directions = _atlas.get_meta(&"facing_rows")
	_back_directions = _atlas.get_meta(&"back_rows", Vector2i(2, 3))
	_directions_in_columns = _atlas.get_meta(&"directions_in_columns", false)
	_shown_cell = Vector2i((_atlas.region.position / _atlas.region.size).round())
	_standing_frame = _shown_cell.y if _directions_in_columns else _shown_cell.x
	_direction = _shown_cell.x if _directions_in_columns else _shown_cell.y
	_faces_left = _direction == _front_directions.x
	var steps: Vector2i = _atlas.get_meta(&"step_frames", Vector2i(0, 2))
	_walk_cycle = PackedInt32Array([_standing_frame, steps.x, _standing_frame, steps.y])
	_pose_cache[_shown_cell] = {"texture": texture, "outline": outline.texture, "mask": _hit_mask}


func _set_hovered(hovered: bool) -> void:
	var was_hovered := _hovered
	super._set_hovered(hovered)
	if _hovered and not was_hovered and _atlas != null and _atlas.has_meta(&"facing_rows"):
		_face_pointer()


func _face_pointer() -> void:
	if not _clickable or _pose_locked or _cinematic:
		return
	var local_point := get_local_mouse_position()
	var side := _front_directions.x if local_point.x < size.x * 0.5 else _front_directions.y
	var cell := _cell(_standing_frame, side)
	var pose := _pose(cell)
	var mask: BitMap = pose["mask"]
	# Stay under the pointer when the other facing has a narrower silhouette.
	var pixel := Vector2i(local_point / size * Vector2(mask.get_size()))
	if Rect2i(Vector2i.ZERO, mask.get_size()).has_point(pixel) and mask.get_bitv(pixel):
		_direction = side
		_faces_left = side == _front_directions.x
		_apply_pose(cell, pose)


func face_target() -> void:
	_face_vector(_look_at - _walk_position)
	_show_frame(_standing_frame)


func _face_vector(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	if absf(direction.x) >= absf(direction.y) * 0.16:
		_faces_left = direction.x < 0.0
	var threshold := 0.14 if _direction in [_back_directions.x, _back_directions.y] else 0.27
	var directions := _back_directions if direction.y < -absf(direction.x) * threshold else _front_directions
	_direction = directions.x if _faces_left else directions.y


func _cell(frame: int, direction: int) -> Vector2i:
	return Vector2i(direction, frame) if _directions_in_columns else Vector2i(frame, direction)


func _show_frame(frame: int) -> void:
	if _walk_cycle.is_empty():
		return
	var cell := _cell(frame, _direction)
	if cell != _shown_cell:
		_apply_pose(cell, _pose(cell))


func _pose(cell: Vector2i) -> Dictionary:
	if _pose_cache.has(cell):
		return _pose_cache[cell]
	var frame := AtlasTexture.new()
	frame.atlas = _atlas.atlas
	frame.region = Rect2(Vector2(cell) * _atlas.region.size, _atlas.region.size)
	frame.filter_clip = true
	var pose := {"texture": frame}
	if not decorative:
		var mask := BitMap.new()
		mask.create_from_image_alpha(frame.get_image())
		pose["mask"] = mask
		pose["outline"] = _make_outline(mask)
	_pose_cache[cell] = pose
	return pose


func _apply_pose(cell: Vector2i, pose: Dictionary) -> void:
	_shown_cell = cell
	texture = pose["texture"]
	if not decorative:
		_hit_mask = pose["mask"]
		outline.texture = pose["outline"]
		_update_outline_size()
