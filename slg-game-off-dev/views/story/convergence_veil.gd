extends CanvasLayer

const SURFACE_PORT := preload("res://assets/art/map/surface_harbor.png")
const INNER_WORKSHOP := preload("res://assets/art/map/inner_workshop.png")
const INNER_RESTAURANT := preload("res://assets/art/map/inner_restaurant.png")
const SURFACE_BELL := preload("res://assets/art/rooms/tower/bell_frame.png")
const INNER_BELL := preload("res://assets/art/rooms/tower/inner/bell_frame.png")
const SURFACE_GEARS := preload("res://assets/art/rooms/tower/gears.png")
const INNER_GEARS := preload("res://assets/art/rooms/tower/inner/gears.png")

var _site: StringName
var _inner := false
var _elapsed := 0.0
var _ghosts: Array[Sprite2D] = []
var _origins: Array[Vector2] = []


func set_location(which: StringName, inner: bool) -> void:
	if _site == which and _inner == inner:
		return
	_site = which
	_inner = inner
	if is_node_ready():
		_build()


func _ready() -> void:
	layer = 4
	_build()


func _build() -> void:
	for ghost in _ghosts:
		ghost.queue_free()
	_ghosts.clear()
	_origins.clear()
	match _site:
		&"map":
			if _inner:
				_add_ghost(SURFACE_PORT, Vector2(363, 181), 0.23)
			else:
				_add_ghost(INNER_WORKSHOP, Vector2(256, 158), 0.28)
				_add_ghost(INNER_RESTAURANT, Vector2(397, 162), 0.25)
		&"tower":
			_add_ghost(SURFACE_BELL if _inner else INNER_BELL, Vector2(313, 172), 1.26)
			_add_ghost(SURFACE_GEARS if _inner else INNER_GEARS, Vector2(292, 181), 1.24)
	set_process(not _ghosts.is_empty())


func _add_ghost(art: Texture2D, where: Vector2, zoom: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = art
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.scale = Vector2(zoom, zoom)
	ghost.position = where
	ghost.modulate = Color(0.988, 0.827, 0.63, 0.15) if _inner else Color(0.751, 0.773, 1.0, 0.15)
	add_child(ghost)
	_ghosts.append(ghost)
	_origins.append(where)


func _process(delta: float) -> void:
	_elapsed += delta
	for index in _ghosts.size():
		var phase := _elapsed + index
		var sway := Vector2(sin(phase * 1.53) * 5.0, cos(phase * 1.07) * 3.0)
		_ghosts[index].position = (_origins[index] + sway).round()
		_ghosts[index].modulate.a = 0.15 + sin(phase * 1.23) * 0.10
