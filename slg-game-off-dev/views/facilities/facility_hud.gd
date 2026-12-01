@tool
class_name FacilityHUD
extends "res://views/hud/game_hud.gd"

@export var facility_title := "设施":
	set(value):
		facility_title = value
		if is_node_ready():
			set_location(facility_title, _inner_world)

@export var title_color := Color.WHITE:
	set(value):
		title_color = value
		if is_node_ready():
			set_location_colors(title_color, detail_color)

@export var detail_color := Color(0.76, 0.72, 0.66):
	set(value):
		detail_color = value
		if is_node_ready():
			set_location_colors(title_color, detail_color)

@export var feedback_at_top := false

var _inner_world := false


func _ready() -> void:
	super._ready()
	$EndDay.offset_top = -86.0
	$EndDay.offset_bottom = -29.0
	if not feedback_at_top:
		%Feedback.anchor_left = 1.0
		%Feedback.anchor_right = 1.0
		%Feedback.offset_left = -218.0
		%Feedback.offset_top = 70.0
		%Feedback.offset_right = -10.0
		%Feedback.offset_bottom = 115.0
	set_location(facility_title, _inner_world)
	set_location_colors(title_color, detail_color)


func set_inner_world(is_inner_world: bool) -> void:
	_inner_world = is_inner_world
	set_location(facility_title, _inner_world)


func _has_back_button() -> bool:
	return true
