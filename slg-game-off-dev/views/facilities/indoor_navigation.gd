extends Node2D

const GRID_SIZE := 4
const FOOT_CLEARANCE := 4.0
const DEPTH_OFFSET := 512
const NEIGHBORS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, 1)]

@export var floor: PackedVector2Array
@export var footprints: Array[PackedVector2Array]
## Each occluder samples an existing room-art sprite using a viewport polygon.
@export var occluders: Array[Dictionary]

var _paths := AStar2D.new()
var _cells: Dictionary[Vector2i, int] = {}
var _components: Dictionary[int, int] = {}
var _component_points: Array[PackedInt64Array] = []
var _furniture: Array[Dictionary] = []
var _occlusion_layer: Node2D


func _ready() -> void:
	if floor.size() < 3:
		return
	var bounds := Rect2(floor[0], Vector2.ZERO)
	for point in floor:
		bounds = bounds.expand(point)
	var first := Vector2i((bounds.position / GRID_SIZE).floor())
	var last := Vector2i((bounds.end / GRID_SIZE).ceil())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var point := Vector2(cell * GRID_SIZE)
			if can_stand(point):
				var id := _cells.size()
				_cells[cell] = id
				_paths.add_point(id, point)
	for cell: Vector2i in _cells:
		var id := _cells[cell]
		for direction: Vector2i in NEIGHBORS:
			var neighbor := _cells.get(cell + direction, -1) as int
			if neighbor >= 0 and can_cross(_paths.get_point_position(id), _paths.get_point_position(neighbor)):
				_paths.connect_points(id, neighbor)
	for id: int in _cells.values():
		if not _components.has(id):
			_index_component(id)


func _index_component(start: int) -> void:
	var index := _component_points.size()
	var pending := PackedInt64Array([start])
	_components[start] = index
	var cursor := 0
	while cursor < pending.size():
		for neighbor in _paths.get_point_connections(pending[cursor]):
			if not _components.has(neighbor):
				_components[neighbor] = index
				pending.append(neighbor)
		cursor += 1
	_component_points.append(pending)


func install_occluders(parent: CanvasLayer) -> void:
	_occlusion_layer = Node2D.new()
	_occlusion_layer.name = "FurnitureDepth"
	parent.add_child(_occlusion_layer)
	var images := {}
	for definition in occluders:
		var sprite := get_parent().get_node(definition["sprite"]) as Sprite2D
		var polygon: PackedVector2Array = definition["polygon"]
		var depth: float = definition["depth"]
		var inverse := sprite.get_global_transform().affine_inverse()
		var uv := PackedVector2Array()
		for point in polygon:
			uv.append(inverse * point)
		var prop := Polygon2D.new()
		prop.polygon = polygon
		prop.uv = uv
		prop.texture = sprite.texture
		prop.texture_filter = TEXTURE_FILTER_NEAREST
		prop.z_index = draw_depth(depth)
		_occlusion_layer.add_child(prop)
		if not images.has(sprite):
			images[sprite] = sprite.texture.get_image()
		_furniture.append({
			"depth": depth, "polygon": polygon, "transform": inverse, "image": images[sprite],
		})


func set_occluders_visible(value: bool) -> void:
	if is_instance_valid(_occlusion_layer):
		_occlusion_layer.visible = value


func draw_depth(feet_y: float) -> int:
	return roundi(feet_y) - DEPTH_OFFSET


func is_occluded(point: Vector2, feet_y: float) -> bool:
	for prop in _furniture:
		if draw_depth(feet_y) > draw_depth(prop["depth"]):
			continue
		if not Geometry2D.is_point_in_polygon(point, prop["polygon"]):
			continue
		var sample: Vector2 = prop["transform"] * point
		var pixel := Vector2i(sample.floor())
		var art: Image = prop["image"]
		if Rect2i(Vector2i.ZERO, art.get_size()).has_point(pixel) and art.get_pixelv(pixel).a > 0.25:
			return true
	return false


func can_stand(point: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(point, floor) or _near_boundary(point, floor):
		return false
	for footprint in footprints:
		if Geometry2D.is_point_in_polygon(point, footprint) or _near_boundary(point, footprint):
			return false
	return true


func nearest_floor(point: Vector2) -> Vector2:
	if _cells.is_empty() or (can_stand(point) and _nearest_point(point, _paths.get_point_ids(), true) >= 0):
		return point
	return _paths.get_point_position(_nearest_point(point, _paths.get_point_ids()))


func find_route(start: Vector2, destination: Vector2) -> PackedVector2Array:
	if start.distance_to(destination) < 1.0:
		return PackedVector2Array()
	if can_cross(start, destination):
		return PackedVector2Array([destination])
	var origin := _nearest_point(start, _paths.get_point_ids(), true)
	if origin < 0:
		return PackedVector2Array()
	var reachable := _component_points[_components[origin]]
	var end := _nearest_point(destination, reachable, true) if can_stand(destination) else -1
	var use_requested_destination := end >= 0
	if not use_requested_destination:
		end = _nearest_point(destination, reachable)
	var steps := _paths.get_point_path(origin, end)
	if use_requested_destination:
		steps.append(destination)
	var route := PackedVector2Array()
	var anchor := start
	var next := 0
	while next < steps.size():
		var far := next
		while far + 1 < steps.size() and can_cross(anchor, steps[far + 1]):
			far += 1
		var target := steps[far]
		if not can_cross(anchor, target):
			return PackedVector2Array()
		if not anchor.is_equal_approx(target):
			route.append(target)
		anchor = target
		next = far + 1
	return route


func can_cross(start: Vector2, finish: Vector2) -> bool:
	var samples := maxi(1, ceili(start.distance_to(finish) / 1.5))
	for index in range(samples + 1):
		if not can_stand(start.lerp(finish, float(index) / samples)):
			return false
	return true


func _nearest_point(point: Vector2, points: PackedInt64Array, check_approach := false) -> int:
	var nearest := -1
	var distance := INF
	for id in points:
		var cell_center := _paths.get_point_position(id)
		var candidate := point.distance_squared_to(cell_center)
		if candidate < distance and (not check_approach or can_cross(point, cell_center)):
			distance = candidate
			nearest = id
	return nearest


func _near_boundary(point: Vector2, polygon: PackedVector2Array) -> bool:
	for index in polygon.size():
		var nearest := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
		if point.distance_squared_to(nearest) < FOOT_CLEARANCE * FOOT_CLEARANCE:
			return true
	return false
