class_name FacilityActor
extends SpriteHotspot

@export var patrol_offsets := PackedVector2Array()
@export_range(8.0, 70.0, 1.0) var patrol_speed := 23.0
@export_range(0.0, 3.0, 0.05) var patrol_start_delay := 0.35
@export var decorative := false

const STOP_SECONDS := 0.52
const STEP_SECONDS := 0.13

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


func _ready() -> void:
	super._ready()
	if decorative:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_clickable(false)
	_atlas = texture as AtlasTexture
	if _atlas != null and _atlas.has_meta(&"facing_rows"):
		_prepare_frames()
		if not decorative:
			mouse_entered.connect(_face_pointer)
	visibility_changed.connect(_refresh_processing)
	set_patrol(position, patrol_offsets)


func set_patrol(origin: Vector2, offsets: PackedVector2Array) -> void:
	patrol_offsets = offsets
	_origin = origin
	_walk_position = origin
	position = origin.round()
	_waypoint = 1 if not offsets.is_empty() and offsets[0] == Vector2.ZERO else 0
	_wait = patrol_start_delay
	_stride = 0.0
	_refresh_processing()


func walk_cinematic_to(destination: Vector2) -> void:
	var start := position
	var distance := start.distance_to(destination)
	if distance < 1.0:
		return
	set_process(false)
	var duration := clampf(distance / 92.0, 0.4, 1.7)
	var movement := destination - start
	_faces_left = movement.x < 0.0
	var facing := _back_directions if movement.y < -absf(movement.x) * 0.35 else _front_directions
	_direction = facing.x if _faces_left else facing.y
	var walk := create_tween()
	walk.tween_method(func(progress: float) -> void:
		position = start.lerp(destination, progress).round()
		if not _walk_cycle.is_empty():
			_show_frame(_walk_cycle[int(progress * duration / STEP_SECONDS) % _walk_cycle.size()]),
		0.0, 1.0, duration,
	)
	await walk.finished
	set_patrol(destination, PackedVector2Array())
	_show_frame(_standing_frame)


func _refresh_processing() -> void:
	var visible_here := is_visible_in_tree()
	set_process(visible_here and patrol_offsets.size() > 1)
	if not visible_here:
		_show_frame(_standing_frame)


func _process(delta: float) -> void:
	if _hovered or _pressed:
		return
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		_show_frame(_standing_frame)
		return
	if _wait > 0.0:
		_wait -= delta
		return

	var target := _origin + patrol_offsets[_waypoint]
	var travel := target - _walk_position
	_walk_position = _walk_position.move_toward(target, patrol_speed * delta)
	position = _walk_position.round()
	if absf(travel.x) > 0.01:
		_faces_left = travel.x < 0.0
	var away := travel.y < -absf(travel.x) * 0.35
	var directions := _back_directions if away else _front_directions
	_direction = directions.x if _faces_left else directions.y

	if _walk_position.is_equal_approx(target):
		_waypoint = (_waypoint + 1) % patrol_offsets.size()
		_wait = STOP_SECONDS
		_stride = 0.0
		_show_frame(_standing_frame)
	elif not _walk_cycle.is_empty():
		_stride += delta
		_show_frame(_walk_cycle[int(_stride / STEP_SECONDS) % _walk_cycle.size()])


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


func _face_pointer() -> void:
	var local_point := get_local_mouse_position()
	var side := _front_directions.x if local_point.x < size.x * 0.5 else _front_directions.y
	var cell := _cell(_standing_frame, side)
	var pose := _pose(cell)
	var mask: BitMap = pose["mask"]
	# Stay under the pointer when the other facing has a narrower silhouette.
	var pixel := Vector2i(local_point / size * Vector2(mask.get_size()))
	if Rect2i(Vector2i.ZERO, mask.get_size()).has_point(pixel) and mask.get_bitv(pixel):
		_apply_pose(cell, pose)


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
