extends Node2D

const LIGHT_SHADER := preload("res://views/story/cinema_light.gdshader")
const BellSound := preload("res://views/story/bell_sound.gd")
const BALCONY := preload("res://assets/art/story/fusion_balcony.png")
const PLAZA := preload("res://assets/art/story/fusion_plaza.png")
const PANORAMA := preload("res://assets/art/story/fusion_panorama.png")
const SHOT_ART := {7: BALCONY, 8: PLAZA, 9: PANORAMA}
const SHIP_TRACKS := {
	7: Vector3(490.0, 63.0, 0.106),
	8: Vector3(144.0, 58.0, 0.056),
	9: Vector3(474.0, 66.0, 0.104),
}
const CAMERA_START := {7: 1.13, 8: 1.04, 9: 1.15}
const CAMERA_END := {7: 1.04, 8: 1.20, 9: 1.0}
const FOCUS_POINTS := {7: Vector2(320, 161), 8: Vector2(307, 153), 9: Vector2(320, 160)}
const CLOCK_ORIGIN := Vector2(318, 160)
const WALK_FRAMES := [0, 1, 2, 1]
const WIFE_START := Vector2(273, 204)
const WIFE_END := Vector2(286, 202)
const HUSBAND_START := Vector2(388, 182)
const HUSBAND_END := Vector2(314, 200)
const WARM := Color("#ffc480")
const COOL := Color("#92d5fd")

var _shot := 7
var _shot_time := 0.0
var _line := -1
var _husband_steps := 0.0
var _wife_steps := 0.0
var _light: ShaderMaterial
var _shot_presented := false
var _bell: AudioStreamPlayer

@onready var _camera: Camera2D = $Camera
@onready var _backdrop: Sprite2D = $Backdrop
@onready var _ship: Sprite2D = $Airship
@onready var _distant_ship: Sprite2D = $DistantAirship
@onready var _couple: Node2D = $Couple
@onready var _wife: Sprite2D = $Couple/Wife
@onready var _husband: Sprite2D = $Couple/Husband
@onready var _mirror: Polygon2D = $Couple/Wife/MirrorRim
@onready var _mirror_glass: Polygon2D = $Couple/Wife/MirrorRim/MirrorGlass
@onready var _balcony_cast: Node2D = $BalconyCast
@onready var _accents: Node2D = $Accents
@onready var _shot_shade: ColorRect = $ShotTransition/Shade


func _ready() -> void:
	_light = ShaderMaterial.new()
	_light.shader = LIGHT_SHADER
	$Atmosphere.material = _light
	_accents.draw.connect(_draw_accents)
	set_fusion_scene(_shot)


func set_fusion_scene(number: int) -> void:
	if not SHOT_ART.has(number):
		return
	_shot = number
	if _light == null:
		return
	_shot_time = 0.0
	_line = -1
	_husband_steps = 0.0
	_wife_steps = 0.0
	_backdrop.texture = SHOT_ART[number]
	_couple.visible = number == 8
	_balcony_cast.visible = number == 7
	_distant_ship.visible = number != 8
	_light.set_shader_parameter(&"focus", Vector2(0.47, 0.49) if number == 8 else Vector2(0.5, 0.40))
	_light.set_shader_parameter(&"key_origin", Vector2(0.45, 0.5) if number == 8 else Vector2(0.20, 0.23))
	_light.set_shader_parameter(&"fill_origin", Vector2(0.62, 0.42) if number == 8 else Vector2(0.80, 0.52))
	_light.set_shader_parameter(&"edge_strength", 0.37 if number == 8 else 0.28)
	_ship.self_modulate = Color("#dce0f2") if number == 7 else Color("#f5e6d0")
	_process(0.0)


func present_fusion_scene(number: int) -> void:
	if not _shot_presented:
		_shot_presented = true
		set_fusion_scene(number)
		return
	var input_guard := Control.new()
	UIManager.mount_modal(input_guard, func(_event: InputEvent) -> bool: return true)
	var cut := create_tween().set_trans(Tween.TRANS_SINE)
	cut.tween_property(_shot_shade, "color:a", 1.0, 0.18)
	cut.tween_callback(set_fusion_scene.bind(number))
	cut.tween_property(_shot_shade, "color:a", 0.0, 0.27)
	await cut.finished
	UIManager.unmount_modal(input_guard)
	input_guard.queue_free()


func ring_bell() -> void:
	if is_instance_valid(_bell):
		_bell.stop()
		_bell.queue_free()
	_bell = BellSound.ring(self)


func show_fusion_line(index: int) -> void:
	_line = index


func _process(delta: float) -> void:
	_shot_time += delta
	var drift := smoothstep(0.0, 1.0, clampf(_shot_time / 4.3, 0.0, 1.0))
	var zoom: float = lerpf(CAMERA_START[_shot], CAMERA_END[_shot], drift)
	var viewport_center := Vector2(320, 180)
	var margin := viewport_center - viewport_center / zoom
	var focus: Vector2 = FOCUS_POINTS[_shot]
	_camera.position = focus.clamp(viewport_center - margin, viewport_center + margin)
	_camera.zoom = Vector2.ONE * zoom

	var track: Vector3 = SHIP_TRACKS[_shot]
	var speed := 10.0 if _shot == 9 else 6.0
	_ship.position = Vector2(fposmod(track.x - _shot_time * speed + 120.0, 880.0) - 120.0,
		track.y + sin(_shot_time * 0.88) * 1.7).round()
	_ship.scale = Vector2.ONE * track.z
	_distant_ship.position = Vector2(fposmod(125.0 + _shot_time * 3.0, 710.0) - 34.0,
		104.0 + sin(_shot_time * 0.52) * 2.0).round()
	_light.set_shader_parameter(&"elapsed", _shot_time)
	_light.set_shader_parameter(&"stability", 1.0)
	_light.set_shader_parameter(&"key_strength", (0.17 if _shot == 7 else 0.24) + 0.045 * sin(_shot_time * 1.05))
	_light.set_shader_parameter(&"fill_strength", 0.095 if _shot != 8 else 0.12)
	if _shot == 8:
		_update_reunion(delta)
	_accents.queue_redraw()


func _update_reunion(delta: float) -> void:
	# The fallback runs when previewing the scene without the dialogue system.
	var husband_moving := _line >= 2 or (_line < 0 and _shot_time > 0.25)
	var wife_moving := _line >= 7 or (_line < 0 and _shot_time > 2.3)
	if husband_moving:
		_husband_steps = minf(1.0, _husband_steps + delta / 1.55)
	if wife_moving:
		_wife_steps = minf(1.0, _wife_steps + delta / 0.65)
	_husband.position = HUSBAND_START.lerp(HUSBAND_END, smoothstep(0.0, 1.0, _husband_steps)).round()
	_husband.scale = Vector2.ONE * lerpf(1.11, 1.40, _husband_steps)
	_husband.frame = 3 + WALK_FRAMES[int(_husband_steps * 12.0) % WALK_FRAMES.size()] if _husband_steps > 0.0 and _husband_steps < 1.0 else 4
	_wife.position = WIFE_START.lerp(WIFE_END, _wife_steps).round()
	if _wife_steps > 0.0 and _wife_steps < 1.0:
		_wife.frame = WALK_FRAMES[int(_wife_steps * 6.0) % WALK_FRAMES.size()]
	elif _line in [0, 1, 2]:
		_wife.frame = 7
	else:
		_wife.frame = 1
	_mirror.position = Vector2(12, lerpf(-17.0, -13.0, _wife_steps))
	_mirror.rotation = lerpf(-0.16, 0.22, _wife_steps)
	var shimmer := pow((sin(_shot_time * 2.9) + 1.0) * 0.5, 7.0) * (1.0 - _wife_steps)
	_mirror_glass.color = Color("#7f99bb").lerp(Color("#e0f9fa"), shimmer * 0.58)


func _draw_accents() -> void:
	if _shot == 8:
		_draw_foot_shadow(_wife.position, 13.0)
		_draw_foot_shadow(_husband.position, 14.0 * _husband.scale.x / 1.40)
	else:
		for wisp in 3:
			_draw_high_cloud(wisp)
	if _shot == 7:
		var time := _shot_time - 0.08
		for wave in 2:
			var progress := (time - float(wave) * 0.29) / 1.55
			if progress > 0.0 and progress < 1.0:
				var size := lerpf(11.0, 150.0, ease(progress, 0.52))
				var color := WARM if wave == 0 else COOL
				color.a = sin(PI * progress) * 0.29 * (1.0 - progress)
				_accents.draw_arc(CLOCK_ORIGIN, size, -2.88, 0.22, 36, color, 1.0, true)
	for index in (15 if _shot != 8 else 10):
		var time := _shot_time * (0.36 + 0.04 * (index % 3)) + float(index) * 0.89
		var point := Vector2(
			fposmod(36.0 + float(index * 89) + time * 12.0, 654.0) - 7.0,
			(224.0 if _shot == 8 else 159.0) - fposmod(float(index * 41) + time * 8.0, 122.0)
		).round()
		var alpha := pow(0.5 + 0.5 * sin(time * 3.5), 3.0) * (0.39 if _shot == 8 else 0.53)
		var color := WARM if index % 3 != 0 else COOL
		color.a = alpha
		_accents.draw_rect(Rect2(point, Vector2(2, 1) if index % 4 == 0 else Vector2.ONE), color)


func _draw_foot_shadow(at: Vector2, size: float) -> void:
	_accents.draw_set_transform(at - Vector2(0, 2), 0.0, Vector2(1.0, 0.26))
	_accents.draw_circle(Vector2.ZERO, size, Color(0.11, 0.09, 0.21, 0.30))
	_accents.draw_set_transform(Vector2.ZERO)


func _draw_high_cloud(wisp: int) -> void:
	var drift := fposmod(_shot_time * (6.0 - wisp) + 261.0 * wisp, 930.0) - 140.0
	var high := 110.0 - 19.0 * wisp
	var tint := Color(0.75, 0.77, 0.89, 0.046)
	for strand in 3:
		var at := Vector2(drift - 12.0 * strand, high + 4.0 * strand).round()
		_accents.draw_rect(Rect2(at, Vector2(112.0 - 22.0 * strand, 2.0)), tint)
