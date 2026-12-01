extends Node2D

signal facility_selected(facility_id: StringName)

const AIRFLOW_FPS := 14.0
const AIRSHIP_BOB_HEIGHT := 2.1
const AIRSHIP_DRIFT_RANGE := 0.9
const AIRSHIP_FLOAT_LAG := 0.35

static var _wake_frame := 0.0

@onready var _airship: Node2D = $Airship
@onready var _airflow: Sprite2D = $Airship/Airflow
@onready var _far_wing: ShaderMaterial = $Airship/FarWing/Art.material
@onready var _near_wing: ShaderMaterial = $Airship/NearWing/Art.material
@onready var _airship_origin := _airship.position

func _ready() -> void:
	for entrance: BaseButton in $Entrances.get_children():
		entrance.pressed.connect(facility_selected.emit.bind(entrance.get_meta(&"facility_id")))


func set_active(active: bool) -> void:
	visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if active:
		_airflow.frame = int(_wake_frame)


func entrance_for(facility_id: StringName) -> Control:
	for entrance: Control in $Entrances.get_children():
		if entrance.get_meta(&"facility_id") == facility_id:
			return entrance
	return null


func _process(delta: float) -> void:
	var frame_count := _airflow.hframes * _airflow.vframes
	_wake_frame = fposmod(_wake_frame + delta * AIRFLOW_FPS, frame_count)
	_airflow.frame = int(_wake_frame)


func track_island_motion(island_phase: float) -> void:
	var phase := island_phase - AIRSHIP_FLOAT_LAG
	_airship.position = _airship_origin + Vector2(AIRSHIP_DRIFT_RANGE * cos(phase), AIRSHIP_BOB_HEIGHT * sin(phase))
	var lift := -cos(phase)
	_far_wing.set_shader_parameter(&"flap", 0.005 * lift)
	_near_wing.set_shader_parameter(&"flap", 0.006 * lift)
