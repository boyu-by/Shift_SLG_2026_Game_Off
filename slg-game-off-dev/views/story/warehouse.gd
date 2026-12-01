extends Node2D

const Art := preload("res://views/ui/ui_art.gd")
const InteractionGuide := preload("res://views/facilities/interaction_guide.gd")
const SURFACE := preload("res://assets/art/story/warehouse_surface.png")
const INNER := preload("res://assets/art/story/warehouse_inner.png")
const WAREHOUSE := &"warehouse"

var _time := 0.0

@onready var _backdrop: Sprite2D = $Backdrop
@onready var _prompt: Button = $Interaction/Prompt
@onready var _needle: Node2D = $Needle


func _ready() -> void:
	var inner := SceneRouter.current_world == SceneRouter.World.INNER
	_backdrop.texture = INNER if inner else SURFACE
	Art.button_family(
		_prompt, "info/" + Art.world_folder(inner) + "/button_",
		5.0, Vector4(12, 3, 12, 3)
	)
	Art.button_text(_prompt, Art.INNER_LIGHT if inner else Art.INK)
	Art.button_focus(_prompt, inner)
	_prompt.pressed.connect(_interact)
	GameSession.state_changed.connect(_refresh)
	_refresh()
	InteractionGuide.attach(self, $Interaction, func() -> Control: return _prompt if _prompt.visible else null)


func _refresh() -> void:
	_prompt.text = GameSession.facility_prompt(WAREHOUSE)
	_prompt.size = Vector2(0.0, 27.0)
	_prompt.position.x = floorf((640.0 - _prompt.size.x) * 0.5)
	_prompt.visible = not _prompt.text.is_empty()
	var stage := GameSession.story_stage()
	_needle.rotation = 2.1 if stage == "arrival" else -0.65
	set_process(stage == "compass")


func _process(delta: float) -> void:
	_time += delta
	_needle.rotation = fmod(_time * 2.6 + sin(_time * 7.0), TAU)


func _interact() -> void:
	GameSession.open_early_facility(WAREHOUSE)


func operate_here() -> void:
	if _prompt.visible:
		_interact()
