extends SpriteHotspot

signal facility_selected(facility_id: StringName, display_name: String)

@export var facility_id: StringName
@export var inner_display_name: String
@export var inner_texture: Texture2D
@export var inner_tint := Color.WHITE
@export var ground_inset := 0.0

@onready var _surface_texture: Texture2D = texture
@onready var _surface_tint := self_modulate

static var _appearances: Dictionary = {}


func _ready() -> void:
	super._ready()
	activated.connect(_select_facility)


func show_world(inner: bool) -> void:
	_set_pressed(false)
	var appearance := inner_texture if inner and inner_texture else _surface_texture
	if texture != appearance:
		texture = appearance
		_rebuild_hotspot_mask()
	self_modulate = inner_tint if inner else _surface_tint
	name_tag.text = inner_display_name if inner and not inner_display_name.is_empty() else display_name


func ground_y() -> float:
	return position.y + size.y - ground_inset


func _rebuild_hotspot_mask() -> void:
	if texture == null or texture.resource_path.is_empty():
		super._rebuild_hotspot_mask()
		return
	var key := "%s|%s" % [texture.resource_path, size]
	if not _appearances.has(key):
		super._rebuild_hotspot_mask()
		if outline.texture:
			_appearances[key] = [_hit_mask, outline.texture]
		return
	var appearance: Array = _appearances[key]
	_hit_mask = appearance[0]
	outline.texture = appearance[1]
	_update_outline_size()


func _outline_padding(mask_size: Vector2i) -> Vector2i:
	if not Rect2(Vector2.ZERO, size).has_area():
		return super._outline_padding(mask_size)
	return Vector2i((Vector2(mask_size) / size).round()).max(Vector2i.ONE)


func _select_facility() -> void:
	facility_selected.emit(facility_id, name_tag.text)
