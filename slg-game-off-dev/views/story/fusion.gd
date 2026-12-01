extends Node2D

const LIGHT_SHADER := preload("res://views/story/cinema_light.gdshader")
const BellSound := preload("res://views/story/bell_sound.gd")
const AirshipRig := preload("res://views/map/airship_rig.gd")
const SKY := preload("res://assets/art/story/fusion_sky.png")
const BALCONY := preload("res://assets/art/story/fusion_balcony.png")
const PLAZA := preload("res://assets/art/story/fusion_plaza.png")
const PANORAMA := preload("res://assets/art/story/fusion_panorama_foreground.png")
const SHOT_ART := {7: SKY, 8: PLAZA, 9: SKY}
const FOREGROUND_ART := {7: BALCONY, 9: PANORAMA}
const SHIP_TRACKS := {
	7: Vector3(220.0, 68.0, 0.089),
	9: Vector3(537.0, 61.0, 0.089),
}
const CAMERA_START := {7: 1.03, 8: 1.06, 9: 1.09}
const CAMERA_END := {7: 1.07, 8: 1.12, 9: 1.0}
const FOCUS_POINTS := {7: Vector2(329, 187), 8: Vector2(315, 179), 9: Vector2(320, 176)}
const CLOCK_ORIGINS := {7: Vector2(439, 83), 9: Vector2(320, 84)}
const WALK_FRAMES := [0, 1, 2, 1]
const WIFE_START := Vector2(265, 216)
const WIFE_END := Vector2(291, 219)
const HUSBAND_START := Vector2(414, 187)
const HUSBAND_END := Vector2(322, 216)
const WARM := Color("#ffc480")
const COOL := Color("#92d5fd")

var _shot := 7
var _shot_time := 0.0
var _line := -1
var _husband_steps := 0.0
var _wife_steps := 0.0
var _light: ShaderMaterial
var _shot_presented := false
var _cut_input_guard: Control
var _bell: AudioStreamPlayer
var _bell_time := -1.0

@onready var _camera: Camera2D = $Camera
@onready var _backdrop: Sprite2D = $Backdrop
@onready var _foreground: Sprite2D = $Foreground
@onready var _ship: AirshipRig = $Airship
@onready var _distant_ship: AirshipRig = $DistantAirship
@onready var _couple: Node2D = $Couple
@onready var _wife: Sprite2D = $Couple/Wife
@onready var _husband: Sprite2D = $Couple/Husband
@onready var _mirror: Polygon2D = $Couple/Wife/MirrorRim
@onready var _mirror_glass: Polygon2D = $Couple/Wife/MirrorRim/MirrorGlass
@onready var _balcony_cast: Node2D = $BalconyCast
@onready var _balcony_observers: Array[Sprite2D] = [$BalconyCast/Protagonist, $BalconyCast/Maiden]
@onready var _accents: Node2D = $Accents
@onready var _shot_shade: ColorRect = $ShotTransition/Shade


func _ready() -> void:
	_light = ShaderMaterial.new()
	_light.shader = LIGHT_SHADER
	$Atmosphere.material = _light
	_accents.draw.connect(_draw_accents)
	var stage := GameSession.story_stage()
	if stage.begins_with("fusion_"):
		_shot = clampi(int(stage.right(2)), 7, 9)
	set_fusion_scene(_shot)


func set_fusion_scene(number: int) -> void:
	if not SHOT_ART.has(number):
		return
	_shot = number
	if _light == null:
		return
	_shot_time = 0.0
	_line = -1
	_bell_time = -1.0
	_husband_steps = 0.0
	_wife_steps = 0.0
	_backdrop.texture = SHOT_ART[number]
	_foreground.texture = FOREGROUND_ART.get(number)
	_couple.visible = number == 8
	_balcony_cast.visible = number == 7
	_ship.visible = number != 8
	_distant_ship.visible = number != 8
	_light.set_shader_parameter(&"focus", Vector2(0.48, 0.56) if number == 8 else Vector2(0.52, 0.46))
	_light.set_shader_parameter(&"key_origin", Vector2(0.48, 0.53) if number == 8 else Vector2(0.55, 0.35))
	_light.set_shader_parameter(&"fill_origin", Vector2(0.69, 0.36))
	_light.set_shader_parameter(&"edge_strength", 0.24 if number == 8 else 0.30)
	_light.set_shader_parameter(&"key_light", COOL.lerp(WARM, 0.32) if number == 7 else WARM)
	_light.set_shader_parameter(&"fill_light", COOL if number != 9 else Color("#edd5c6"))
	_ship.modulate = Color("#dce0f2") if number == 7 else Color("#f5e6d0")
	_process(0.0)


func present_fusion_scene(number: int) -> void:
	if not SHOT_ART.has(number):
		return
	var first_shot := not _shot_presented
	_shot_presented = true
	if number == _shot:
		return
	_cut_input_guard = Control.new()
	UIManager.mount_modal(_cut_input_guard, func(_event: InputEvent) -> bool: return true)
	var cut := create_tween().set_trans(Tween.TRANS_SINE)
	if first_shot:
		_shot_shade.color.a = 1.0
		set_fusion_scene(number)
	else:
		cut.tween_property(_shot_shade, "color:a", 1.0, 0.24)
		cut.tween_callback(set_fusion_scene.bind(number))
	cut.tween_property(_shot_shade, "color:a", 0.0, 0.38)
	await cut.finished
	_release_cut_guard()


func _exit_tree() -> void:
	_release_cut_guard()


func _release_cut_guard() -> void:
	if not is_instance_valid(_cut_input_guard):
		return
	UIManager.unmount_modal(_cut_input_guard)
	_cut_input_guard.queue_free()
	_cut_input_guard = null


func ring_bell() -> void:
	if is_instance_valid(_bell):
		_bell.stop()
		_bell.queue_free()
	_bell = BellSound.ring(self)
	_bell_time = _shot_time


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

	if _ship.visible:
		_update_airships()
	var resonance := _bell_glow()
	_light.set_shader_parameter(&"elapsed", _shot_time)
	_light.set_shader_parameter(&"stability", 1.0)
	_light.set_shader_parameter(&"key_strength", (0.20 if _shot == 9 else 0.14) + 0.12 * resonance)
	_light.set_shader_parameter(&"fill_strength", 0.12 if _shot == 7 else 0.07)
	match _shot:
		7:
			for observer in _balcony_observers:
				observer.self_modulate = Color("#c8c6df").lerp(Color("#e1d7ec"), resonance * 0.55)
		8:
			_update_reunion(delta)
	_accents.queue_redraw()


func _update_airships() -> void:
	var track: Vector3 = SHIP_TRACKS[_shot]
	var speed := 9.0 if _shot == 9 else 7.0
	var phase := _shot_time * 0.90
	var x := fposmod(track.x - _shot_time * speed + 84.0, 808.0) - 84.0
	var rise := (1.0 - smoothstep(434.0, 550.0, x)) * 28.0 if _shot == 9 else 0.0
	var center := Vector2(x, track.y - rise + sin(phase) * 4.8)
	_ship.fly_at(center, Vector2.ONE * track.z, cos(phase) * 0.018)
	_ship.set_lift(cos(phase))
	var distant_start := Vector2(550.0, 116.0) if _shot == 7 else Vector2(91.0, 115.0)
	distant_start.x = fposmod(distant_start.x + _shot_time * 4.2 + 45.0, 730.0) - 45.0
	distant_start.y += sin(_shot_time * 0.52) * 2.0
	_distant_ship.fly_at(distant_start, Vector2(-0.039, 0.039), 0.0)


func _update_reunion(delta: float) -> void:
	var husband_moving := _line >= 2
	var wife_moving := _line >= 7
	if husband_moving:
		var duration := 0.86 if wife_moving else 1.48
		_husband_steps = minf(1.0, _husband_steps + delta / duration)
	if wife_moving:
		_wife_steps = minf(1.0, _wife_steps + delta / 0.74)
	_husband.visible = husband_moving
	_husband.modulate.a = smoothstep(0.0, 0.14, _husband_steps)
	_husband.position = HUSBAND_START.lerp(HUSBAND_END, smoothstep(0.0, 1.0, _husband_steps))
	_husband.scale = Vector2.ONE * lerpf(1.12, 1.32, _husband_steps)
	_husband.frame = 3 + WALK_FRAMES[int(_husband_steps * 14.0) % WALK_FRAMES.size()] if _husband_steps < 1.0 else 4
	_wife.position = WIFE_START.lerp(WIFE_END, smoothstep(0.0, 1.0, _wife_steps))
	if _wife_steps > 0.0 and _wife_steps < 1.0:
		_wife.frame = WALK_FRAMES[int(_wife_steps * 6.0) % WALK_FRAMES.size()]
	elif _line < 3:
		_wife.frame = 7
	else:
		_wife.frame = 1
	_mirror.position = Vector2(12, lerpf(-17.0, -6.0, _wife_steps))
	_mirror.rotation = lerpf(-0.16, 0.42, _wife_steps)
	_mirror.modulate.a = 1.0 - smoothstep(0.15, 0.85, _wife_steps)
	var shimmer := pow((sin(_shot_time * 2.9) + 1.0) * 0.5, 7.0) * (1.0 - _wife_steps)
	_mirror_glass.color = Color("#7f99bb").lerp(Color("#e0f9fa"), shimmer * 0.58)


func _draw_accents() -> void:
	if _shot == 8:
		_draw_foot_shadow(_wife.position, 13.0)
		if _husband.visible:
			_draw_foot_shadow(_husband.position, 13.0 * _husband.scale.x / 1.32, _husband.modulate.a)
	elif _shot == 7:
		for observer in _balcony_observers:
			_draw_foot_shadow(observer.position, 11.0)
	else:
		for wisp in 3:
			_draw_high_cloud(wisp)
	if _bell_time >= 0.0 and _shot in [7, 9]:
		var time := _shot_time - _bell_time
		for wave in 2:
			var progress := (time - float(wave) * 0.24) / 1.45
			if progress > 0.0 and progress < 1.0:
				var size := lerpf(10.0, 158.0, ease(progress, 0.58))
				var color := WARM if wave == 0 or _shot == 9 else COOL
				color.a = sin(PI * progress) * 0.39 * (1.0 - progress)
				_accents.draw_arc(CLOCK_ORIGINS[_shot], size, -2.90, 0.54, 40, color, 1.2, true)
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


func _bell_glow() -> float:
	if _bell_time < 0.0:
		return 0.0
	var age := _shot_time - _bell_time
	return smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(0.13, 1.50, age))


func _draw_foot_shadow(at: Vector2, size: float, opacity := 1.0) -> void:
	_accents.draw_set_transform(at - Vector2(0, 2), 0.0, Vector2(1.0, 0.26))
	_accents.draw_circle(Vector2.ZERO, size, Color(0.11, 0.09, 0.21, 0.38 * opacity))
	_accents.draw_set_transform(Vector2.ZERO)


func _draw_high_cloud(wisp: int) -> void:
	var drift := fposmod(_shot_time * (6.0 - wisp) + 261.0 * wisp, 930.0) - 140.0
	var high := 110.0 - 19.0 * wisp
	var tint := Color(0.75, 0.77, 0.89, 0.046)
	for strand in 3:
		var at := Vector2(drift - 12.0 * strand, high + 4.0 * strand).round()
		_accents.draw_rect(Rect2(at, Vector2(112.0 - 22.0 * strand, 2.0)), tint)
