extends Node2D

const BALCONY := preload("res://assets/art/story/fusion_balcony.png")
const PLAZA := preload("res://assets/art/story/fusion_plaza.png")
const PANORAMA := preload("res://assets/art/story/fusion_panorama.png")
const SHOT_ART := {7: BALCONY, 8: PLAZA, 9: PANORAMA}
const SHIP_TRACKS := {
	7: Vector3(490.0, 56.0, 0.12),
	8: Vector3(134.0, 50.0, 0.066),
	9: Vector3(476.0, 61.0, 0.105),
}
const WALK_FRAMES := [0, 1, 2, 1]
const HUSBAND_START := Vector2(356, 196)
const HUSBAND_END := Vector2(296, 201)

var _shot := 7
var _shot_time := 0.0

@onready var _backdrop: Sprite2D = $Backdrop
@onready var _ship: Sprite2D = $Airship
@onready var _couple: Node2D = $Couple
@onready var _husband: Sprite2D = $Couple/Husband


func _ready() -> void:
	set_fusion_scene(_shot)


func set_fusion_scene(number: int) -> void:
	if not SHOT_ART.has(number):
		return
	_shot = number
	if _backdrop == null:
		return
	_shot_time = 0.0
	_backdrop.texture = SHOT_ART[number]
	_couple.visible = number == 8
	_husband.frame = 4
	_husband.position = HUSBAND_START
	var track: Vector3 = SHIP_TRACKS[number]
	_ship.position = Vector2(track.x, track.y)
	_ship.scale = Vector2(track.z, track.z)


func _process(delta: float) -> void:
	_shot_time += delta
	var track: Vector3 = SHIP_TRACKS[_shot]
	_ship.position.x = fposmod(track.x - _shot_time * 8.0 + 84.0, 808.0) - 84.0
	_ship.position.y = roundf(track.y + sin(_shot_time * 0.8) * 2.0)
	if _shot != 8:
		return
	var approach := clampf((_shot_time - 0.35) / 1.7, 0.0, 1.0)
	_husband.position = HUSBAND_START.lerp(HUSBAND_END, approach).round()
	_husband.frame = 3 + WALK_FRAMES[int(_shot_time / 0.15) % WALK_FRAMES.size()] if approach > 0.0 and approach < 1.0 else 4
