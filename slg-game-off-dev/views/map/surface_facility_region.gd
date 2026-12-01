extends TextureButton

## Visible pieces of the building boundary in local map coordinates.
@export var footprints: Array[PackedVector2Array] = []
@export var display_name := ""
@export var name_offset := Vector2.ZERO

@onready var _name_tag: Label = $NameTag


func _ready() -> void:
	_name_tag.text = display_name
	_name_tag.self_modulate.a = 0.0
	_name_tag.position += name_offset
	mouse_entered.connect(_refresh_highlight.bind(true))
	mouse_exited.connect(_refresh_highlight)
	focus_entered.connect(_refresh_highlight.bind(true))
	focus_exited.connect(_refresh_highlight)
	visibility_changed.connect(_refresh_highlight)
	_refresh_highlight()


func shows_name() -> bool:
	return _name_tag.visible


func _has_point(point: Vector2) -> bool:
	for footprint in footprints:
		if Geometry2D.is_point_in_polygon(point, footprint):
			return true
	return false


func guide_anchor() -> Vector2:
	var largest := Rect2()
	for footprint in footprints:
		if footprint.is_empty():
			continue
		var bounds := Rect2(footprint[0], Vector2.ZERO)
		for point in footprint:
			bounds = bounds.expand(point)
		if bounds.get_area() > largest.get_area():
			largest = bounds
	return largest.get_center() if largest.has_area() else size * 0.5


func _refresh_highlight(play_sound := false) -> void:
	var highlighted := is_visible_in_tree() and (is_hovered() or has_focus())
	if play_sound and highlighted and not _name_tag.visible and not disabled and not UIManager.has_modal() and not SceneRouter.is_changing_scene():
		GameAudio.focus_facility(false)
	_name_tag.visible = highlighted
	queue_redraw()


func _draw() -> void:
	if not _name_tag.visible:
		return
	for footprint in footprints:
		if footprint.size() < 3:
			continue
		var outline := footprint.duplicate()
		outline.append(footprint[0])
		draw_polyline(outline, Color(1.0, 0.87, 0.55), 1.15, true)
