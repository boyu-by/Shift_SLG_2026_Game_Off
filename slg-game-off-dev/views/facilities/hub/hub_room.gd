extends "res://views/facilities/facility_room.gd"

@onready var _researcher: SpriteHotspot = %Researcher
@onready var _escort: SpriteHotspot = %Escort


func _ready() -> void:
	super._ready()
	_researcher.hide()
	_escort.hide()
	_show_ambient_actors(true)
