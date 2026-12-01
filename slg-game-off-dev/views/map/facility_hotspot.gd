extends SpriteHotspot

signal facility_selected(facility_id: StringName, display_name: String)

@export var facility_id: StringName
@export var ground_inset := 0.0
@export var name_offset := Vector2.ZERO
@export var guide_position := Vector2(0.5, 0.5)
@export var chimney_cutout := Rect2i()

static var _appearances: Dictionary = {}

var _highlighted := false


func _ready() -> void:
	super._ready()
	name_tag.position += name_offset
	activated.connect(_select_facility)


func _update_highlight() -> void:
	var highlighted := _clickable and is_visible_in_tree() and (_hovered or has_focus())
	if highlighted and not _highlighted and not UIManager.has_modal() and not SceneRouter.is_changing_scene():
		GameAudio.focus_facility(true)
	_highlighted = highlighted
	super._update_highlight()


func ground_y() -> float:
	return position.y + size.y - ground_inset


func guide_anchor() -> Vector2:
	return size * guide_position


func _rebuild_hotspot_mask() -> void:
	if texture == null or texture.resource_path.is_empty():
		super._rebuild_hotspot_mask()
		return
	var key := "%s|%s|%s" % [texture.resource_path, size, chimney_cutout]
	if not _appearances.has(key):
		if chimney_cutout.has_area():
			var image := texture.get_image()
			image.fill_rect(chimney_cutout, Color.TRANSPARENT)
			_hit_mask = BitMap.new()
			_hit_mask.create_from_image_alpha(image)
			outline.texture = _make_outline(_hit_mask)
			_update_outline_size()
		else:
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


func _make_outline(mask: BitMap) -> ImageTexture:
	var stencil := super._make_outline(mask).get_image()
	var bounds := mask.get_size()
	var padding := _outline_padding(bounds)
	# Use the same opaque pixels for picking and for the inner edge of the ring.
	# Clearing the interior also keeps translucent sprite pixels from turning gold.
	for y in bounds.y:
		for x in bounds.x:
			if mask.get_bit(x, y):
				stencil.set_pixelv(Vector2i(x, y) + padding, Color.TRANSPARENT)
	return ImageTexture.create_from_image(stencil)


func _select_facility() -> void:
	facility_selected.emit(facility_id, name_tag.text)
