extends Node2D

signal facility_selected(facility_id: StringName)

const AIRFLOW_FPS := 20.0

@onready var _airship: Node2D = $Airship
@onready var _airflow: Sprite2D = $Airship/Airflow
@onready var _far_wing: ShaderMaterial = $Airship/FarWing/Art.material
@onready var _near_wing: ShaderMaterial = $Airship/NearWing/Art.material
@onready var _airship_origin := _airship.position

var _elapsed := 0.0


func _ready() -> void:
	for entrance: BaseButton in $Entrances.get_children():
		entrance.pressed.connect(facility_selected.emit.bind(entrance.get_meta(&"facility_id")))


func set_active(active: bool) -> void:
	visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_elapsed += delta
	_airship.position = _airship_origin + Vector2(1.6 * sin(_elapsed * 0.72), 3.6 * sin(_elapsed * 1.06))
	_airflow.frame = int(_elapsed * AIRFLOW_FPS) % (_airflow.hframes * _airflow.vframes)
	var flap := sin(_elapsed * 2.4)
	_far_wing.set_shader_parameter(&"flap", 0.050 * flap)
	_near_wing.set_shader_parameter(&"flap", -0.058 * flap)
