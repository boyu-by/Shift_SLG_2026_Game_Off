extends Node2D

const GRID_SIZE := 5
const FOOT_CLEARANCE := 4.0
const DEPTH_OFFSET := 512

@export var floor: PackedVector2Array
@export var footprints: Array[PackedVector2Array]
## Each occluder samples an existing room-art sprite using a viewport polygon.
@export var occluders: Array[Dictionary]

var _grid := AStarGrid2D.new()
var _floor_cells: Array[Vector2i] = []
var _furniture: Array[Dictionary] = []


func _ready() -> void:
	var bounds := Rect2(floor[0], Vector2.ZERO)
	for point in floor:
		bounds = bounds.expand(point)
	var first := Vector2i((bounds.position / GRID_SIZE).floor())
	var last := Vector2i((bounds.end / GRID_SIZE).ceil())
	_grid.region = Rect2i(first, last - first + Vector2i.ONE)
	_grid.cell_size = Vector2.ONE * GRID_SIZE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_grid.update()
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var point := _grid.get_point_position(cell)
			if can_stand(point):
				_floor_cells.append(cell)
			else:
				_grid.set_point_solid(cell)


func install_occluders(parent: CanvasLayer) -> void:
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
		parent.add_child(prop)
		if not images.has(sprite):
			images[sprite] = sprite.texture.get_image()
		_furniture.append({
			"depth": depth, "polygon": polygon, "transform": inverse, "image": images[sprite],
		})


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
	if can_stand(point) or _floor_cells.is_empty():
		return point
	return _grid.get_point_position(_nearest_cell(point, false))


func find_route(start: Vector2, destination: Vector2) -> PackedVector2Array:
	var finish := nearest_floor(destination)
	if start.distance_to(finish) < 1.0:
		return PackedVector2Array()
	if can_cross(start, finish):
		return PackedVector2Array([finish])
	var origin_cell := _nearest_cell(start, true)
	var destination_cell := _nearest_cell(finish, true)
	if not _grid.is_in_boundsv(origin_cell) or not _grid.is_in_boundsv(destination_cell):
		return PackedVector2Array()
	var steps := _grid.get_point_path(origin_cell, destination_cell)
	if steps.is_empty():
		return PackedVector2Array()
	if not finish.is_equal_approx(steps[-1]):
		steps.append(finish)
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


func _nearest_cell(point: Vector2, check_approach: bool) -> Vector2i:
	var nearest := _grid.region.position - Vector2i.ONE
	var distance := INF
	for cell in _floor_cells:
		var cell_center := _grid.get_point_position(cell)
		var candidate := point.distance_squared_to(cell_center)
		if candidate < distance and (not check_approach or can_cross(point, cell_center)):
			distance = candidate
			nearest = cell
	return nearest


func _near_boundary(point: Vector2, polygon: PackedVector2Array) -> bool:
	for index in polygon.size():
		var nearest := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
		if point.distance_squared_to(nearest) < FOOT_CLEARANCE * FOOT_CLEARANCE:
			return true
	return false
