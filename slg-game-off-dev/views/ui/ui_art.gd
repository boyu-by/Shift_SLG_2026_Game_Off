extends RefCounted

const ROOT := "res://assets/art/ui/"
const TEXT_LIGHT := Color("#fff0d4")
const INNER_LIGHT := Color("#f3eaff")
const INK := Color("#3d2836")
const STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]

static var _styles: Dictionary[String, StyleBoxTexture] = {}
static var _focus_frames: Dictionary[bool, StyleBoxFlat] = {}
static var _badge_hover: Dictionary[String, StyleBoxTexture] = {}
static var _badge_disabled: Dictionary[String, StyleBoxTexture] = {}


static func world_folder(inner: bool) -> String:
	return "inner" if inner else "surface"


static func texture(key: String) -> Texture2D:
	return load(ROOT + key + ".png") as Texture2D


static func frame(key: String, border: float, margins: Vector4, region := Rect2()) -> StyleBoxTexture:
	var cache_key := "%s/%s/%s/%s" % [key, border, margins, region]
	if _styles.has(cache_key):
		return _styles[cache_key]
	var style := StyleBoxTexture.new()
	style.texture = texture(key)
	if region != Rect2():
		style.region_rect = region
	style.texture_margin_left = border
	style.texture_margin_top = border
	style.texture_margin_right = border
	style.texture_margin_bottom = border
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	_styles[cache_key] = style
	return style


static func panel(control: Control, key: String, border: float, margins: Vector4) -> void:
	control.add_theme_stylebox_override(&"panel", frame(key, border, margins))


static func button(control: Button, textures: Array, border: float, margins: Vector4, region := Rect2()) -> void:
	for index in STATES.size():
		var image_index: int = index if index < 3 else (2 if index == 3 else 3)
		var key: String = textures[mini(image_index, textures.size() - 1)]
		control.add_theme_stylebox_override(STATES[index], frame(key, border, margins, region))


static func button_family(control: Button, prefix: String, border := 4.0, margins := Vector4(9, 3, 9, 3)) -> void:
	button(control, [prefix + "normal", prefix + "hover", prefix + "pressed", prefix + "disabled"], border, margins)


static func badge(control: Button, prefix: String, inner: bool) -> void:
	button(control, [prefix + "_normal", prefix + "_pressed"], 0, Vector4.ZERO)
	apply_badge_feedback(control, prefix + "_normal", inner)


static func apply_badge_feedback(control: Button, art_key: String, inner: bool) -> void:
	var normal := frame(art_key, 0, Vector4.ZERO)
	if not _badge_hover.has(art_key):
		var hover := normal.duplicate() as StyleBoxTexture
		hover.modulate_color = Color(1.13, 1.12, 1.10)
		_badge_hover[art_key] = hover
		var disabled := normal.duplicate() as StyleBoxTexture
		disabled.modulate_color = Color(0.72, 0.72, 0.72, 0.56)
		_badge_disabled[art_key] = disabled
	control.add_theme_stylebox_override(&"hover", _badge_hover[art_key])
	control.add_theme_stylebox_override(&"disabled", _badge_disabled[art_key])
	button_focus(control, inner)


static func button_focus(control: Button, inner: bool) -> void:
	if not _focus_frames.has(inner):
		var outline := StyleBoxFlat.new()
		outline.draw_center = false
		outline.set_border_width_all(1)
		outline.set_corner_radius_all(2)
		outline.border_color = Color("#c1b5e9b0") if inner else Color("#ffe0a4c0")
		_focus_frames[inner] = outline
	control.add_theme_stylebox_override(&"focus", _focus_frames[inner])


static func button_text(control: Button, color: Color, disabled := Color("#bbb3ad")) -> void:
	for slot in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		control.add_theme_color_override(slot, color)
	control.add_theme_color_override(&"font_disabled_color", disabled)


static func caption(control: Button, key: String, caption_size: Vector2) -> void:
	var label := TextureRect.new()
	label.name = "ArtworkCaption"
	label.texture = texture(key)
	label.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	label.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.offset_left = -caption_size.x * 0.5
	label.offset_right = caption_size.x * 0.5
	label.offset_top = -caption_size.y * 0.5
	label.offset_bottom = caption_size.y * 0.5
	control.tooltip_text = control.text
	control.text = ""
	control.draw.connect(func() -> void: label.modulate.a = 0.55 if control.disabled else 1.0)
