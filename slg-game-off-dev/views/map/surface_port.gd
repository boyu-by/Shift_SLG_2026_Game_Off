extends Node2D

signal facility_selected(facility_id: StringName)

const AIRFLOW_FPS := 20.0
const AIRSHIP_BOB_PERIOD := 4.78
const AIRSHIP_BOB_HEIGHT := 16.0
const WING_REFERENCE_SPEED := 21.0
const WING_RESPONSE_SECONDS := 1.00

@onready var _airship: Node2D = $Airship
@onready var _airflow: Sprite2D = $Airship/Airflow
@onready var _far_wing: ShaderMaterial = $Airship/FarWing/Art.material
@onready var _near_wing: ShaderMaterial = $Airship/NearWing/Art.material
@onready var _airship_origin := _airship.position

var _elapsed := 0.0
var _wing_lift := 0.0


func _ready() -> void:
	for entrance: BaseButton in $Entrances.get_children():
		entrance.pressed.connect(facility_selected.emit.bind(entrance.get_meta(&"facility_id")))


func set_active(active: bool) -> void:
	visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_elapsed += delta
	var drift := 3.5 * sin(_elapsed * 0.4734)
	var bob_rate := TAU / AIRSHIP_BOB_PERIOD
	var bob_phase := _elapsed * bob_rate
	var bob := AIRSHIP_BOB_HEIGHT * sin(bob_phase)
	_airship.position = _airship_origin + Vector2(drift, bob)
	_airflow.frame = int(_elapsed * AIRFLOW_FPS) % (_airflow.hframes * _airflow.vframes)
	var vertical_speed := AIRSHIP_BOB_HEIGHT * bob_rate * cos(bob_phase)
	var target_lift := clampf(-vertical_speed / WING_REFERENCE_SPEED, -1.0, 1.0)
	var response := 1.0 - exp(-delta / WING_RESPONSE_SECONDS)
	_wing_lift = lerpf(_wing_lift, target_lift, response)
	_far_wing.set_shader_parameter(&"flap", 0.0618 * _wing_lift)
	_near_wing.set_shader_parameter(&"flap", 0.0709 * _wing_lift)
