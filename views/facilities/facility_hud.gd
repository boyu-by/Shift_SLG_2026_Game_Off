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

var _inner_world := false


func _ready() -> void:
	if not Engine.is_editor_hint():
		# An exported facility can lose the inherited offsets from game_hud.tscn.
		_layout_bottom_actions()
		_quest_toggle.offset_left = -103.0
		_quest_toggle.offset_top = 17.0
		_quest_toggle.offset_right = -16.0
		_quest_toggle.offset_bottom = 42.0
		_quest_drawer.offset_left = -244.0
		_quest_drawer.offset_top = 45.0
		_quest_drawer.offset_right = -10.0
		_quest_drawer.offset_bottom = -47.0
		_task_notice.offset_top = 10.0
		_feedback.offset_top = 10.0
		var copy: VBoxContainer = $TaskNotice/Copy
		copy.offset_left = 28.0
		copy.offset_top = 6.0
		copy.offset_right = -28.0
		copy.offset_bottom = -7.0
		var left: TextureRect = $TaskNotice/LeftOrnament
		left.offset_left = 7.0
		left.offset_right = 28.0
		var right: TextureRect = $TaskNotice/RightOrnament
		right.set_anchor(SIDE_LEFT, 1.0, true)
		right.set_anchor(SIDE_RIGHT, 1.0, true)
		right.offset_left = -28.0
		right.offset_right = -7.0
		for ornament: TextureRect in [left, right]:
			ornament.set_anchor(SIDE_TOP, 0.5, true)
			ornament.set_anchor(SIDE_BOTTOM, 0.5, true)
			ornament.offset_top = -8.0
			ornament.offset_bottom = 7.0
	super._ready()
	set_location(facility_title, _inner_world)
	set_location_colors(title_color, detail_color)


func _layout_bottom_actions() -> void:
	var back: Button = $BackButton
	var end_day: Button = $EndDay
	back.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	back.offset_left = -139.0
	back.offset_top = -30.0
	back.offset_right = -21.0
	back.offset_bottom = -8.0
	end_day.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	end_day.offset_right = back.offset_right
	end_day.offset_left = end_day.offset_right - 114.0
	end_day.offset_bottom = back.offset_top - 8.0
	end_day.offset_top = end_day.offset_bottom - 57.0


func set_inner_world(is_inner_world: bool) -> void:
	_inner_world = is_inner_world
	set_location(facility_title, _inner_world)


func _has_back_button() -> bool:
	return not Engine.is_editor_hint() and GameSession.chapter_number() > 0
