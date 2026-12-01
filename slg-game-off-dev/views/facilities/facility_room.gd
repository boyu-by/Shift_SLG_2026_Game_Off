extends Node2D

@export var facility_id: StringName
@export_enum("Surface", "Inner") var world: int = 0

const Art := preload("res://views/ui/ui_art.gd")
const CompassApproach := preload("res://views/story/compass_approach.gd")
const TowerPlaza := preload("res://views/story/tower_plaza.gd")
const InteractionGuide := preload("res://views/facilities/interaction_guide.gd")

@onready var _hud: FacilityHUD = $Interface/FacilityHUD
@onready var _ambient_actors := get_node_or_null("Interface/AmbientActors") as Control
@onready var _navigation := get_node_or_null("IndoorNavigation")

var _story_control: Button
var _plaza: Node2D

func _ready() -> void:
	if _navigation != null:
		_navigation.install_occluders($Interface)
	_hud.set_inner_world(world == SceneRouter.World.INNER)
	_hud.back_requested.connect(_return_to_map)
	_hud.shift_requested.connect(_shift_world)
	InteractionGuide.attach(self, $Interface, _operation_target)
	if facility_id == SceneRouter.TOWER:
		_story_control = Button.new()
		_story_control.name = "LocalInteraction"
		_story_control.theme = _hud.theme
		_story_control.position = Vector2(238, 230)
		_story_control.custom_minimum_size = Vector2(164, 26)
		_story_control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		$Interface.add_child(_story_control)
		var inner := world == SceneRouter.World.INNER
		Art.button_family(_story_control, "info/" + Art.world_folder(inner) + "/button_", 5, Vector4(10, 4, 10, 4))
		Art.button_text(_story_control, Art.INNER_LIGHT if inner else Art.INK)
		_story_control.pressed.connect(_open_story_interaction)
		GameSession.state_changed.connect(_refresh_story_control)
		DialogueSystem.dialogue_visibility_changed.connect(_refresh_story_control_visibility)
		_refresh_story_control()


func _refresh_story_control() -> void:
	_story_control.text = GameSession.facility_prompt(facility_id)
	_refresh_story_control_visibility()
	_refresh_plaza()


func _refresh_story_control_visibility() -> void:
	_story_control.visible = not _story_control.text.is_empty() and not DialogueSystem.is_open()


func _refresh_plaza() -> void:
	var stage := GameSession.story_stage()
	var outdoors := GameSession.chapter_number() == 4 and stage in ["plaza", "couple"]
	if outdoors and _plaza == null:
		_plaza = TowerPlaza.new()
		_plaza.name = "TowerPlaza"
		add_child(_plaza)
	if _plaza != null:
		_plaza.visible = outdoors
		if outdoors:
			_plaza.call(&"set_view", world == SceneRouter.World.INNER, stage == "couple")
	$Backdrop.visible = not outdoors
	$RoomArt.visible = not outdoors
	if _navigation != null:
		_navigation.set_occluders_visible(not outdoors)
	_show_ambient_actors(not outdoors)
	var bell := get_node_or_null("Interface/TowerBell") as Control
	if bell != null:
		bell.visible = not outdoors and GameSession.chapter_number() != 4


func _open_story_interaction() -> void:
	GameSession.open_early_facility(facility_id)


func _interaction_target() -> Control:
	var objective := GameSession.main_objective()
	var here: bool = objective.get("destination") == facility_id
	var escort := get_node_or_null("Interface/EscortCast")
	if is_instance_valid(escort):
		for actor: Control in escort.get_children():
			if actor.is_visible_in_tree():
				return actor
	if here and facility_id == SceneRouter.RESTAURANT:
		var guests := get_node_or_null("Interface/TrainingActors")
		if is_instance_valid(guests):
			for actor: Control in guests.get_children():
				if actor.name not in [&"Hunter", &"Sailor"] and actor.is_visible_in_tree():
					return actor
	for name_path in ["LocalInteraction", "InspectMirror", "TrainingDevice", "TowerBell", "Resident"]:
		var target := get_node_or_null("Interface/" + name_path) as Control
		if target != null and target.is_visible_in_tree() and target.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return target
	var guests := get_node_or_null("Interface/TrainingActors")
	if is_instance_valid(guests):
		for actor: Control in guests.get_children():
			if actor.is_visible_in_tree():
				return actor
	return null


func _operation_target() -> Control:
	for path in ["TrainingDevice", "InspectMirror", "TowerBell", "LocalInteraction"]:
		var control := get_node_or_null("Interface/" + path) as Control
		if control != null and control.is_visible_in_tree() and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return control
	return null


func operate_here() -> void:
	if GameSession.open_early_facility(facility_id):
		return
	var target := _interaction_target()
	if target is SpriteHotspot:
		target.activated.emit()
	elif target is BaseButton and not target.disabled:
		target.pressed.emit()


func play_compass_approach() -> void:
	if facility_id != &"tower":
		return
	var cover := Control.new()
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIManager.mount_modal(cover, func(_event: InputEvent) -> bool: return true)
	await CompassApproach.play($Interface, world == SceneRouter.World.INNER)
	UIManager.unmount_modal(cover)
	cover.queue_free()


func _show_ambient_actors(show_actors: bool) -> void:
	if _ambient_actors != null:
		_ambient_actors.visible = show_actors


func _unhandled_input(event: InputEvent) -> void:
	if not UIManager.has_modal() and event.is_action_pressed(&"shift_world"):
		get_viewport().set_input_as_handled()
		_shift_world()


func _shift_world() -> void:
	SceneRouter.shift_facility(facility_id, world)


func _return_to_map() -> void:
	if not UIManager.has_modal() and GameSession.chapter_number() > 0:
		GameAudio.play(&"back_to_map", 0.9)
		SceneRouter.return_to_map(world)
