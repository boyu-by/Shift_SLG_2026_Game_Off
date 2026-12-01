extends Node2D

const GHOST_MATERIAL := preload("res://views/effects/convergence_ghost.gdshader")
const INNER_CLOCK := preload("res://assets/art/map/inner_tower.png")
const INNER_WORKSHOP := preload("res://assets/art/map/inner_workshop.png")
const INNER_POTION_ROOM := preload("res://assets/art/map/inner_potion_room.png")
const SURFACE_WORKSHOP := preload("res://assets/art/map/workshop.png")
const SURFACE_RESTAURANT := preload("res://assets/art/map/restaurant.png")
const SURFACE_BELL := preload("res://assets/art/rooms/tower/bell_frame.png")
const INNER_BELL := preload("res://assets/art/rooms/tower/inner/bell_frame.png")
const SURFACE_GEARS := preload("res://assets/art/rooms/tower/gears.png")
const INNER_GEARS := preload("res://assets/art/rooms/tower/inner/gears.png")

var _site: StringName
var _inner := false
var _phase := 0.0
var _ghosts: Array[Sprite2D] = []
var _origins: Array[Vector2] = []


func set_location(site: StringName, inner: bool) -> void:
	if _site == site and _inner == inner:
		return
	_site = site
	_inner = inner
	_build()


func _build() -> void:
	for ghost in _ghosts:
		remove_child(ghost)
		ghost.queue_free()
	_ghosts.clear()
	_origins.clear()
	match _site:
		&"map":
			if _inner:
				_add_ghost(SURFACE_WORKSHOP, Vector2(306, 196), 92.0)
				_add_ghost(SURFACE_RESTAURANT, Vector2(389, 177), 101.0)
			else:
				_add_ghost(INNER_CLOCK, Vector2(313, 124), 66.0)
				_add_ghost(INNER_WORKSHOP, Vector2(220, 164), 97.0)
				_add_ghost(INNER_POTION_ROOM, Vector2(400, 179), 100.0)
		&"plaza":
			_add_ghost(SURFACE_WORKSHOP if _inner else INNER_WORKSHOP, Vector2(171, 125), 143.0)
			_add_ghost(SURFACE_RESTAURANT if _inner else INNER_POTION_ROOM, Vector2(495, 122), 141.0)
		&"tower":
			_add_ghost(SURFACE_BELL if _inner else INNER_BELL, Vector2(328, 178), 327.0)
			_add_ghost(SURFACE_GEARS if _inner else INNER_GEARS, Vector2(311, 188), 315.0)
	_update_ghosts()
	set_process(not _ghosts.is_empty() and DisplayServer.get_name() != "headless")


func _add_ghost(art: Texture2D, origin: Vector2, width: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = art
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.scale = Vector2.ONE * (width / art.get_width())
	var echo := ShaderMaterial.new()
	echo.shader = GHOST_MATERIAL
	echo.set_shader_parameter(&"edge_tint", Color("#f3c287") if _inner else Color("#a2bef7"))
	echo.set_shader_parameter(&"phase_offset", _ghosts.size() * 0.18)
	ghost.material = echo
	add_child(ghost)
	_ghosts.append(ghost)
	_origins.append(origin)


func _process(delta: float) -> void:
	_phase += delta
	_update_ghosts()


func _update_ghosts() -> void:
	var map_zoom: Vector3 = SceneRouter.map_view if _site == &"map" else Vector3(0.0, 0.0, 1.0)
	position = Vector2(map_zoom.x, map_zoom.y)
	scale = Vector2.ONE * map_zoom.z
	var intensity := 1.0 if _site == &"map" else 0.78
	for index in _ghosts.size():
		var wave := _phase + index * 0.63
		var overlap := 0.5 + 0.5 * cos(wave * 1.46)
		var offset := Vector2(3.0 + overlap * 7.0, -2.0 + sin(wave * 1.06) * 2.2)
		_ghosts[index].position = _origins[index] + offset
		var echo := _ghosts[index].material as ShaderMaterial
		echo.set_shader_parameter(&"phase", _phase)
		echo.set_shader_parameter(&"echo_opacity", (0.21 + overlap * 0.22) * intensity)
