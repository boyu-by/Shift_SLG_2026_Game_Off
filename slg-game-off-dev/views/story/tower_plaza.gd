extends Node2D

const SURFACE := preload("res://assets/art/story/tower_plaza_surface.png")
const INNER := preload("res://assets/art/story/tower_plaza_inner.png")
const POLICE := preload("res://assets/art/characters/police_sheet.png")
const OPERATOR := preload("res://assets/art/characters/operator_sheet.png")
const DETECTIVE := preload("res://assets/art/characters/detective_sheet.png")
const APPRENTICE := preload("res://assets/art/characters/apprentice_sheet.png")
const WIFE := preload("res://assets/art/characters/resident_sheet.png")
const HUSBAND := preload("res://assets/art/characters/librarian_sheet.png")

var _backdrop: Sprite2D
var _first: Sprite2D
var _second: Sprite2D
var _mirror: Polygon2D


func set_view(inner: bool, couple: bool) -> void:
	if _backdrop == null:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		z_index = 4
		_backdrop = Sprite2D.new()
		_backdrop.centered = false
		add_child(_backdrop)
		_first = _make_actor(Vector2(292, 205))
		_second = _make_actor(Vector2(340, 205))
		_mirror = Polygon2D.new()
		_mirror.polygon = PackedVector2Array([
			Vector2(-8, -13), Vector2(8, -13), Vector2(11, -7), Vector2(8, 8),
			Vector2(-8, 8), Vector2(-11, -7),
		])
		_mirror.position = Vector2(340, 185)
		_mirror.color = Color("#bbad8f")
		add_child(_mirror)
		move_child(_mirror, _second.get_index())
	_backdrop.texture = INNER if inner else SURFACE
	_first.texture = (HUSBAND if inner else WIFE) if couple else (DETECTIVE if inner else POLICE)
	_second.texture = (WIFE if inner else HUSBAND) if couple else (APPRENTICE if inner else OPERATOR)
	_second.scale = Vector2(0.47, 0.47) if couple else Vector2.ONE
	_second.modulate = Color("#bdb7ef") if couple else Color.WHITE
	_mirror.visible = couple


func _make_actor(at: Vector2) -> Sprite2D:
	var actor := Sprite2D.new()
	actor.hframes = 3
	actor.vframes = 4
	actor.frame = 1
	actor.position = at
	actor.offset = Vector2(0, -22)
	add_child(actor)
	return actor
