extends Node2D

const GRID_SIZE := 4
const DEPTH_STRIP_WIDTH := 4.0
const FOOT_CLEARANCE := 4.0
const DEPTH_OFFSET := 512
const NEIGHBORS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, 1)]
static var _occlusion_art: Dictionary[String, Dictionary] = {}

@export var floor: PackedVector2Array
@export var footprints: Array[PackedVector2Array]
## Each occluder uses a room-art sprite inside a viewport polygon. A depth range
## follows the left and right floor edges of a wide, diagonal piece of furniture.
@export var occluders: Array[Dictionary]

var _paths := AStar2D.new()
var _cells: Dictionary[Vector2i, int] = {}
var _components: Dictionary[int, int] = {}
var _component_points: Array[PackedInt64Array] = []
var _point_ids: PackedInt64Array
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
	_point_ids = _paths.get_point_ids()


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
	var room := get_parent()
	for definition in occluders:
		var sprite := room.get_node(definition["sprite"]) as Sprite2D
		var polygon: PackedVector2Array = definition["polygon"]
		var art := _visible_sprite_art(sprite, room.scene_file_path)
		if definition.has("depth_range"):
			_add_sloping_occluder(polygon, definition["depth_range"], art)
		else:
			_add_occluder(polygon, definition["depth"], art)


func _add_sloping_occluder(polygon: PackedVector2Array, depths: Vector2, art: Dictionary) -> void:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	var strips := maxi(1, ceili(bounds.size.x / DEPTH_STRIP_WIDTH))
	for index in strips:
		var left := bounds.position.x + bounds.size.x * float(index) / strips
		var right := bounds.position.x + bounds.size.x * float(index + 1) / strips
		var clip := PackedVector2Array([
			Vector2(left, bounds.position.y - 1), Vector2(right, bounds.position.y - 1),
			Vector2(right, bounds.end.y + 1), Vector2(left, bounds.end.y + 1),
		])
		var depth := lerpf(depths.x, depths.y, (float(index) + 0.5) / strips)
		for slice in Geometry2D.intersect_polygons(polygon, clip):
			_add_occluder(slice, depth, art)


func _add_occluder(polygon: PackedVector2Array, depth: float, art: Dictionary) -> void:
	var inverse: Transform2D = art["inverse"]
	var uv := PackedVector2Array()
	for point in polygon:
		uv.append(inverse * point)
	var prop := Polygon2D.new()
	prop.polygon = polygon
	prop.uv = uv
	prop.texture = art["texture"]
	prop.texture_filter = TEXTURE_FILTER_NEAREST
	prop.z_index = draw_depth(depth)
	_occlusion_layer.add_child(prop)
	_furniture.append({
		"depth": depth, "polygon": polygon, "transform": inverse, "image": art["image"],
	})


func _sprite_transform(sprite: Sprite2D) -> Transform2D:
	return sprite.get_global_transform().translated_local(sprite.get_rect().position)


func _visible_sprite_art(sprite: Sprite2D, room_path: String) -> Dictionary:
	var key := "%s/%s" % [room_path, sprite.name]
	if _occlusion_art.has(key):
		return _occlusion_art[key]

	var transform := _sprite_transform(sprite)
	var image := sprite.texture.get_image()
	var result := {"texture": sprite.texture, "image": image, "inverse": transform.affine_inverse()}
	var changed := false
	for sibling in sprite.get_parent().get_children().slice(sprite.get_index() + 1):
		var cover := sibling as Sprite2D
		if cover == null or not cover.visible or cover.texture == null:
			continue
		var cover_image := cover.texture.get_image()
		var cover_to_image := transform.affine_inverse() * _sprite_transform(cover)
		var overlapping := Rect2i(cover_to_image * Rect2(cover_image.get_used_rect()))
		var clip := overlapping.grow(1).intersection(image.get_used_rect())
		if not clip.has_area():
			continue
		if image.is_compressed():
			image.decompress()
		if cover_image.is_compressed():
			cover_image.decompress()
		var image_to_cover := cover_to_image.affine_inverse()
		var cover_bounds := Rect2i(Vector2i.ZERO, cover_image.get_size())
		# Keep the art already drawn above this piece from being covered by its depth copy.
		for y in range(clip.position.y, clip.end.y):
			for x in range(clip.position.x, clip.end.x):
				var pixel := image.get_pixel(x, y)
				if pixel.a == 0.0:
					continue
				var sample := Vector2i((image_to_cover * Vector2(x + 0.5, y + 0.5)).floor())
				if cover_bounds.has_point(sample):
					var coverage := cover_image.get_pixelv(sample).a
					if coverage > 0.0:
						pixel.a *= 1.0 - coverage
						image.set_pixel(x, y, pixel)
						changed = true
	if changed:
		result["texture"] = ImageTexture.create_from_image(image)
	_occlusion_art[key] = result
	return result


func set_occluders_visible(value: bool) -> void:
	if is_instance_valid(_occlusion_layer):
		_occlusion_layer.visible = value


func draw_depth(feet_y: float) -> int:
	return roundi(feet_y) - DEPTH_OFFSET


func is_occluded(point: Vector2, feet_y: float) -> bool:
	if not is_instance_valid(_occlusion_layer) or not _occlusion_layer.visible:
		return false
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
	if _cells.is_empty() or (can_stand(point) and _entry_point(point) >= 0):
		return point
	return _paths.get_point_position(_nearest_point(point, _point_ids))


func find_route(start: Vector2, destination: Vector2) -> PackedVector2Array:
	if start.distance_to(destination) < 1.0:
		return PackedVector2Array()
	if can_cross(start, destination):
		return PackedVector2Array([destination])
	var origin := _entry_point(start)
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


func _entry_point(point: Vector2) -> int:
	var cell := Vector2i((point / GRID_SIZE).round())
	var candidates := PackedInt64Array()
	for y in range(-1, 2):
		for x in range(-1, 2):
			var id: int = _cells.get(cell + Vector2i(x, y), -1)
			if id >= 0:
				candidates.append(id)
	var entry := _nearest_point(point, candidates, true)
	return entry if entry >= 0 else _nearest_point(point, _point_ids, true)


func can_cross(start: Vector2, finish: Vector2) -> bool:
	if not can_stand(start) or not can_stand(finish) or _crosses_boundary(start, finish, floor):
		return false
	for footprint in footprints:
		if _crosses_boundary(start, finish, footprint):
			return false
	return true


func _crosses_boundary(start: Vector2, finish: Vector2, polygon: PackedVector2Array) -> bool:
	for index in polygon.size():
		var edge_start := polygon[index]
		var edge_end := polygon[(index + 1) % polygon.size()]
		var closest := Geometry2D.get_closest_points_between_segments(start, finish, edge_start, edge_end)
		if closest[0].distance_squared_to(closest[1]) < FOOT_CLEARANCE * FOOT_CLEARANCE:
			return true
	return false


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
