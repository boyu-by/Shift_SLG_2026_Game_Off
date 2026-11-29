extends TextureButton

## Visible pieces of the building boundary in local map coordinates.
@export var footprints: Array[PackedVector2Array] = []
@export var display_name := ""
@export var name_offset := Vector2.ZERO

@onready var _name_tag: Label = $NameTag


func _ready() -> void:
	_name_tag.text = display_name
	_name_tag.position += name_offset
	mouse_entered.connect(_refresh_highlight)
	mouse_exited.connect(_refresh_highlight)
	focus_entered.connect(_refresh_highlight)
	focus_exited.connect(_refresh_highlight)
	visibility_changed.connect(_refresh_highlight)
	_refresh_highlight()


func _has_point(point: Vector2) -> bool:
	for footprint in footprints:
		if Geometry2D.is_point_in_polygon(point, footprint):
			return true
	return false


func _refresh_highlight() -> void:
	_name_tag.visible = is_visible_in_tree() and (is_hovered() or has_focus())
	queue_redraw()


func _draw() -> void:
	if not _name_tag.visible:
		return
	for footprint in footprints:
		if footprint.size() < 3:
			continue
		draw_colored_polygon(footprint, Color(1.0, 0.87, 0.55, 0.12))
		var outline := footprint.duplicate()
		outline.append(footprint[0])
		draw_polyline(outline, Color(1.0, 0.83, 0.43), 1.5, true)
