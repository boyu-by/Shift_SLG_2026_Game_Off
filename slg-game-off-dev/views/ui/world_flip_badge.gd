extends Button

const Art := preload("res://views/ui/ui_art.gd")

var _inner := false
var _sample := AtlasTexture.new()
var _plaque := TextureRect.new()
var _caption := Label.new()


func _ready() -> void:
	# Stretch the unlettered strip across the original caption area.
	_sample.region = Rect2(52, 7, 1, 11)
	_plaque.name = "BlankPlaque"
	_plaque.texture_filter = TEXTURE_FILTER_NEAREST
	_plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plaque.mouse_filter = MOUSE_FILTER_IGNORE
	_plaque.texture = _sample
	add_child(_plaque)
	_plaque.set_anchor(SIDE_LEFT, 11.0 / 77.0, true)
	_plaque.set_anchor(SIDE_TOP, 7.0 / 24.0, true)
	_plaque.set_anchor(SIDE_RIGHT, 52.0 / 77.0, true)
	_plaque.set_anchor(SIDE_BOTTOM, 18.0 / 24.0, true)
	_caption.name = "Caption"
	_caption.text = "翻转"
	_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override(&"font_size", 15)
	add_child(_caption)
	_caption.set_anchor(SIDE_LEFT, 6.0 / 77.0, true)
	_caption.set_anchor(SIDE_RIGHT, 62.0 / 77.0, true)
	_caption.set_anchor(SIDE_BOTTOM, 1.0, true)
	_caption.offset_bottom = -1.0
	draw.connect(_refresh_caption)


func skin(inner: bool) -> void:
	_inner = inner
	accessibility_name = tr("翻转世界（Shift）")
	Art.badge(self, "new_hud/" + Art.world_folder(inner) + "/shift", inner)
	_refresh_caption()


func _refresh_caption() -> void:
	var slot := &"normal"
	match get_draw_mode():
		DRAW_HOVER:
			slot = &"hover"
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			slot = &"pressed"
		DRAW_DISABLED:
			slot = &"disabled"
	var style := get_theme_stylebox(slot) as StyleBoxTexture
	if style == null:
		return
	_sample.atlas = style.texture
	_plaque.modulate = style.modulate_color
	var ink := Color("#4b405f") if _inner else Color("#51402d")
	if _inner and slot == &"pressed":
		ink = Art.INNER_LIGHT
	_caption.add_theme_color_override(&"font_color", ink)
