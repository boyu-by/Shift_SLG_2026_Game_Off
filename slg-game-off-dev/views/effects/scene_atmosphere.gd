extends ColorRect

const ATMOSPHERE := preload("res://views/effects/scene_atmosphere.gdshader")

# Origins are normalized to a room's framing so these layers also scale with the canvas.
const PROFILES := {
	&"workshop": [
		[Vector2(0.53, 0.48), Vector2(0.31, 0.59), Color("#f6b277"), Color("#6b9ed0"), 0.155],
		[Vector2(0.47, 0.57), Vector2(0.35, 0.38), Color("#8899f6"), Color("#f6ab69"), 0.164],
	],
	&"restaurant": [
		[Vector2(0.449, 0.431), Vector2(0.63, 0.61), Color("#fbb774"), Color("#f69161"), 0.151],
		[Vector2(0.53, 0.41), Vector2(0.33, 0.62), Color("#d7bbf2"), Color("#73aad3"), 0.145],
	],
	&"shop": [
		[Vector2(0.42, 0.38), Vector2(0.74, 0.46), Color("#edb170"), Color("#928392"), 0.125],
		[Vector2(0.52, 0.60), Vector2(0.68, 0.44), Color("#97ecc6"), Color("#e29bc8"), 0.133],
	],
	&"tower": [
		[Vector2(0.52, 0.55), Vector2(0.50, 0.31), Color("#e7a961"), Color("#97b1a1"), 0.136],
		[Vector2(0.49, 0.52), Vector2(0.50, 0.27), Color("#aca7fb"), Color("#8cd8fc"), 0.154],
	],
	&"hub": [
		[Vector2(0.52, 0.42), Vector2(0.65, 0.60), Color("#e9ba7d"), Color("#a9a0ad"), 0.128],
		[Vector2(0.46, 0.49), Vector2(0.64, 0.31), Color("#a3ccea"), Color("#ac84f4"), 0.135],
	],
	&"mirror": [
		[Vector2(0.54, 0.47), Vector2(0.28, 0.29), Color("#efad69"), Color("#76cbe0"), 0.102],
		[Vector2(0.19, 0.45), Vector2(0.61, 0.47), Color("#f3a762"), Color("#c28dcf"), 0.105],
	],
	&"warehouse": [
		[Vector2(0.44, 0.54), Vector2(0.68, 0.34), Color("#ebb577"), Color("#a2a8c4"), 0.151],
		[Vector2(0.51, 0.55), Vector2(0.69, 0.42), Color("#99daf1"), Color("#c794ee"), 0.149],
	],
	&"map": [
		[Vector2(0.24, 0.25), Vector2(0.73, 0.67), Color("#e9c398"), Color("#b9c7da"), 0.094],
		[Vector2(0.44, 0.26), Vector2(0.81, 0.71), Color("#91b6fb"), Color("#9e86e2"), 0.092],
	],
}

var _phase := 0.0
var _display_hz := 0.0
var _skin: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin = ShaderMaterial.new()
	_skin.shader = ATMOSPHERE
	material = _skin
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(DisplayServer.get_name() != "headless")


func update_view(site: StringName, inner: bool, evening: bool, windy: bool, tower_outside: bool) -> void:
	var palette: Array = PROFILES[site][int(inner)]
	var sky := site == &"map" or tower_outside
	var primary: Color = palette[2]
	var secondary: Color = palette[3]
	if evening:
		primary = primary.lerp(Color("#f5a871") if not inner else Color("#cab1fa"), 0.52)
		secondary = secondary.lerp(Color("#aba0d7") if not inner else Color("#8f8dcd"), 0.40)
	_skin.set_shader_parameter(&"primary_origin", palette[0])
	_skin.set_shader_parameter(&"secondary_origin", palette[1])
	_skin.set_shader_parameter(&"light_color", primary)
	_skin.set_shader_parameter(&"reflected_color", secondary)
	_skin.set_shader_parameter(&"exposure", palette[4] * 1.14 if evening else palette[4])
	_skin.set_shader_parameter(&"outdoor", sky)
	_skin.set_shader_parameter(&"spread", Vector2(0.55, 0.44) if sky else Vector2(0.29, 0.35))
	_skin.set_shader_parameter(&"beam_strength", 0.27 if not inner else 0.16)
	_skin.set_shader_parameter(&"drift", Vector2(0.047, -0.016) if sky and windy else Vector2(0.008, -0.022))


func _process(delta: float) -> void:
	_phase += delta
	_display_hz += delta
	if _display_hz >= 1.0 / 30.0:
		_display_hz = fmod(_display_hz, 1.0 / 30.0)
		_skin.set_shader_parameter(&"phase", _phase)
