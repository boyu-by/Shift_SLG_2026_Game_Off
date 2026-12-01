class_name SpriteHotspot
extends TextureRect

signal activated

@export var display_name: String:
	set(value):
		display_name = value
		if is_node_ready():
			name_tag.text = value
			_update_highlight()

@onready var outline: TextureRect = $Outline
@onready var name_tag: Label = $NameTag

var _hit_mask := BitMap.new()
var _hovered := false
var _clickable := true
var _pressed := false
var _highlight_suppressed := false
var _highlight_motion: Tween


func _ready() -> void:
	name_tag.text = display_name
	_rebuild_hotspot_mask()

	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	focus_entered.connect(_update_highlight)
	focus_exited.connect(_update_highlight)
	resized.connect(_update_outline_size)
	visibility_changed.connect(_on_visibility_changed)


func _rebuild_hotspot_mask() -> void:
	var sprite_image := texture.get_image() if texture else null
	if sprite_image == null or sprite_image.is_empty():
		_hit_mask = BitMap.new()
		outline.texture = null
		push_warning("Sprite hotspot '%s' needs a readable texture." % name)
		return

	_hit_mask = BitMap.new()
	_hit_mask.create_from_image_alpha(sprite_image)
	outline.texture = _make_outline(_hit_mask)
	_update_outline_size()


func set_clickable(clickable: bool) -> void:
	_clickable = clickable
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if clickable else CURSOR_ARROW
	if not clickable:
		_set_pressed(false)
		release_focus()
	_update_highlight()


func set_highlight_suppressed(suppressed: bool) -> void:
	_highlight_suppressed = suppressed
	_update_highlight()


func _has_point(point: Vector2) -> bool:
	var mask_size := _hit_mask.get_size()
	if mask_size == Vector2i.ZERO or not Rect2(Vector2.ZERO, size).has_point(point):
		return false

	# Convert the scaled local point into the texture's original pixel grid.
	var pixel := Vector2i(point / size * Vector2(mask_size))
	return _hit_mask.get_bitv(pixel)


func _gui_input(event: InputEvent) -> void:
	if not _clickable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _has_point(event.position):
			_set_pressed(true)
			accept_event()
		elif not event.pressed and _pressed:
			_set_pressed(false)
			accept_event()
			if _has_point(event.position):
				activated.emit()
		return
	if event.is_action_pressed(&"ui_accept"):
		accept_event()
		activated.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_set_pressed(false)


func _set_pressed(pressed: bool) -> void:
	_pressed = pressed
	if is_node_ready():
		var warm_press := Color("#ffd59c") if SceneRouter.current_world == SceneRouter.World.SURFACE else Color("#e1cbff")
		var tint := warm_press if pressed else Color.WHITE
		outline.modulate = Color(tint, outline.modulate.a)


func _make_outline(mask: BitMap) -> ImageTexture:
	var mask_size := mask.get_size()
	var padding := _outline_padding(mask_size)
	var image_size := mask_size + padding * 2
	var image := Image.create_empty(image_size.x, image_size.y, false, Image.FORMAT_RGBA8)
	var stamp := padding * 2 + Vector2i.ONE
	# Draw the selected border width behind the original sprite.
	for y in range(mask_size.y):
		for x in range(mask_size.x):
			if mask.get_bit(x, y):
				image.fill_rect(Rect2i(Vector2i(x, y), stamp), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _outline_padding(_mask_size: Vector2i) -> Vector2i:
	return Vector2i.ONE


func _update_outline_size() -> void:
	var mask_size := _hit_mask.get_size()
	if mask_size == Vector2i.ZERO:
		return
	var border := size / Vector2(mask_size) * Vector2(_outline_padding(mask_size))
	outline.position = -border
	outline.size = size + border * 2.0


func _set_hovered(hovered: bool) -> void:
	_hovered = hovered
	if not hovered:
		_set_pressed(false)
	_update_highlight()


func _update_highlight() -> void:
	var shown := is_visible_in_tree()
	var highlighted := _clickable and shown and (_hovered or has_focus())
	if _highlight_motion != null:
		_highlight_motion.kill()
	if not shown or _highlight_suppressed:
		_hide_highlight()
		return
	if highlighted and not outline.visible:
		outline.modulate.a = 0.0
		outline.show()
	elif not highlighted and not outline.visible:
		return
	if display_name.is_empty():
		name_tag.hide()
	elif highlighted and not name_tag.visible:
		name_tag.modulate.a = 0.0
		name_tag.show()

	var opacity := 1.0 if highlighted else 0.0
	var duration := 0.10 if highlighted else 0.13
	_highlight_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_highlight_motion.tween_property(outline, "modulate:a", opacity, duration)
	if name_tag.visible:
		_highlight_motion.tween_property(name_tag, "modulate:a", opacity, duration)
	if not highlighted:
		_highlight_motion.finished.connect(_hide_highlight)


func _hide_highlight() -> void:
	outline.hide()
	name_tag.hide()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_set_hovered(false)
