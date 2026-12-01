extends Node2D

signal facility_selected(facility_id: StringName)

const AirshipRig := preload("res://views/map/airship_rig.gd")
const AIRSHIP_BOB_HEIGHT := 5.5
const AIRSHIP_DRIFT_RANGE := 2.0
const AIRSHIP_FLOAT_LAG := 0.55

@onready var _airship: AirshipRig = $Airship
@onready var _airship_center := _airship.position + AirshipRig.CENTER * _airship.scale
@onready var _airship_scale := _airship.scale

func _ready() -> void:
	for entrance: BaseButton in $Entrances.get_children():
		entrance.pressed.connect(facility_selected.emit.bind(entrance.get_meta(&"facility_id")))


func set_active(active: bool) -> void:
	visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func entrance_for(facility_id: StringName) -> Control:
	for entrance: Control in $Entrances.get_children():
		if entrance.get_meta(&"facility_id") == facility_id:
			return entrance
	return null


func entrances() -> Array[Node]:
	return $Entrances.get_children()


func track_island_motion(island_phase: float) -> void:
	var phase := island_phase - AIRSHIP_FLOAT_LAG
	var lift := -cos(phase)
	var drift := Vector2(AIRSHIP_DRIFT_RANGE * cos(phase), AIRSHIP_BOB_HEIGHT * sin(phase))
	_airship.fly_at(_airship_center + drift, _airship_scale, lift * 0.0075)
	_airship.set_lift(lift * 0.75)
