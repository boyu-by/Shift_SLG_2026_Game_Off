extends Node2D

const CENTER := Vector2(416.0, 386.0)
const WAKE_FPS := 14.0

@export var show_wake := true

@onready var _wake: Sprite2D = $Airflow
@onready var _far_wing: ShaderMaterial = $FarWing/Art.material
@onready var _near_wing: ShaderMaterial = $NearWing/Art.material

var _wake_frame := 0.0


func _ready() -> void:
	_wake.visible = show_wake
	set_process(show_wake)


func _process(delta: float) -> void:
	_wake_frame = fposmod(_wake_frame + delta * WAKE_FPS, _wake.hframes * _wake.vframes)
	_wake.frame = int(_wake_frame)


func set_lift(lift: float) -> void:
	_far_wing.set_shader_parameter(&"flap", 0.007 * lift)
	_near_wing.set_shader_parameter(&"flap", 0.009 * lift)


func fly_at(visual_center: Vector2, flight_scale: Vector2, bank: float) -> void:
	scale = flight_scale
	rotation = bank
	position = visual_center - (CENTER * scale).rotated(rotation)
