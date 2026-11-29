extends "res://views/facilities/facility_room.gd"

@onready var _researcher: SpriteHotspot = %Researcher
@onready var _escort: SpriteHotspot = %Escort


func _ready() -> void:
	super._ready()
	_researcher.activated.connect(_open_escort)
	_escort.activated.connect(_open_escort)
	GameSession.state_changed.connect(_refresh_actors)
	_refresh_actors()


func _open_escort() -> void:
	GameSession.open_task(&"chapter1_escort")


func _refresh_actors() -> void:
	var present := not GameSession.is_chapter_two() and not GameSession.is_chapter_complete()
	_researcher.visible = present
	_escort.visible = present
	_show_ambient_actors(not present)
