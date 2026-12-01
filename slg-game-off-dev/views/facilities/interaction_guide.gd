extends Node2D

const SHOW_SECONDS := 7.0
static var _seen: Dictionary[String, bool] = {}

var _room_key: String
var _find_target: Callable
var _elapsed := 0.0
var _target: Control


static func attach(room: Node, layer: Node, find_target: Callable) -> void:
	var key := "%s:%d" % [room.scene_file_path, SceneRouter.current_world]
	if _seen.has(key):
		return
	var hint := new()
	hint.name = "FirstInteractionGuide"
	hint._room_key = key
	hint._find_target = find_target
	layer.add_child(hint)


static func reset_visits() -> void:
	_seen.clear()


func _ready() -> void:
	z_index = 3
	hide()


func _process(delta: float) -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		hide()
		if is_instance_valid(_target):
			queue_free()
		return
	if not is_instance_valid(_target):
		_target = _find_target.call()
		if not is_instance_valid(_target) or _target is FacilityActor:
			_target = null
			return
		if _target is BaseButton and _target.disabled:
			_target = null
			return
		_seen[_room_key] = true
	if not _target.is_visible_in_tree() or _elapsed >= SHOW_SECONDS:
		queue_free()
		return
	_elapsed += delta
	var hotspot := _target as SpriteHotspot
	if hotspot != null and hotspot.name_tag.visible:
		hide()
		return
	var bounds := _target.get_global_rect()
	position = (Vector2(bounds.get_center().x, bounds.position.y - 8.0) + Vector2(0.0, sin(_elapsed * 5.0) * 2.0)).round()
	modulate.a = minf(1.0, (SHOW_SECONDS - _elapsed) * 2.0)
	show()
	queue_redraw()


func _draw() -> void:
	var ink := Color("#efe4ff") if SceneRouter.current_world == SceneRouter.World.INNER else Color("#ffe7a6")
	var diamond := PackedVector2Array([Vector2(0, -17), Vector2(9, -8), Vector2(0, 1), Vector2(-9, -8)])
	draw_colored_polygon(diamond, Color("#2d2437"))
	diamond.append(diamond[0])
	draw_polyline(diamond, ink, 1.5, true)
	draw_line(Vector2(0, -13), Vector2(0, -7), ink, 2.0, true)
	draw_rect(Rect2(-1, -5, 2, 2), ink)
