extends Control

const GameHUD := preload("res://views/hud/game_hud.gd")
const SurfacePort := preload("res://views/map/surface_port.gd")
const FacilityHotspot := preload("res://views/map/facility_hotspot.gd")
const INNER_PEDESTRIAN_SCALE := 640.0 / 768.0
const MAX_ZOOM := 1.65
const ZOOM_STEP := 0.16
const DECK_LAYER := -2048
const GROUND_DEPTH_STEPS := 4.0
const INNER_DECK_SCALE := 1.2
# Center the visible island art below the HUD at the default zoom.
const SURFACE_CENTER_OFFSET := Vector2(-72.0, 2.0)
const INNER_CENTER_OFFSET := Vector2(320.0, 200.0) - Vector2(376.0, 202.0) * INNER_DECK_SCALE
const ISLAND_BOB_HEIGHT := 3.0

@onready var _surface_background: TextureRect = $SurfaceBackground
@onready var _surface_sky: VideoStreamPlayer = $SurfaceSky
@onready var _port: SurfacePort = $SurfacePort
@onready var _inner_sky: TextureRect = $InnerSky
@onready var _inner_deck: Control = $InnerDeck
@onready var _inner_pedestrians: Node2D = $InnerDeck/Island/Pedestrians
@onready var _inner_walkers := _inner_pedestrians.get_children()
@onready var _facilities: Control = $InnerDeck/Facilities
@onready var _hud: GameHUD = $GameHUD
@onready var _map_controls: Label = $MapControls
@onready var _inner_station: Button = $InnerDeck/Facilities/InnerStation
@onready var _inner_library: Button = $InnerDeck/Facilities/ChapterThreeEntrance
@onready var _hotspots := _facilities.get_children().filter(func(child: Node) -> bool: return child is FacilityHotspot)

var _map_zoom := 1.0
var _zoom_goal := 1.0
var _map_offset := Vector2.ZERO
var _zoom_tween: Tween
var _sky_fade: Tween
var _sky_presented := false
var _pan_button: MouseButton = MOUSE_BUTTON_NONE
var _pan_cursor := Vector2.ZERO
var _island_phase := 0.0


func _ready() -> void:
	_surface_background.z_index = DECK_LAYER - 2
	_surface_sky.z_index = DECK_LAYER - 1
	_port.z_index = DECK_LAYER
	_inner_sky.z_index = DECK_LAYER - 1
	_inner_deck.z_index = DECK_LAYER
	for hotspot: FacilityHotspot in _hotspots:
		hotspot.z_index = _ground_depth(hotspot.ground_y() / INNER_PEDESTRIAN_SCALE)
		# Keep the name above the depth-sorted art and below the HUD.
		hotspot.name_tag.z_as_relative = false
		hotspot.name_tag.z_index = -1
	_match_facility_input_order()
	# Read each walker's updated transform after its group animates it.
	process_priority = 1
	SceneRouter.world_changed.connect(_apply_world)
	GameSession.state_changed.connect(_refresh_chapter_three_entrance)
	_inner_station.pressed.connect(_on_facility_selected.bind(SceneRouter.STATION, ""))
	_inner_library.pressed.connect(_on_facility_selected.bind(&"mirror", ""))
	_hud.shift_requested.connect(SceneRouter.shift_map_world)
	_port.facility_selected.connect(_on_facility_selected.bind(""))
	_apply_map_transform(SceneRouter.map_view)
	_zoom_goal = _map_zoom
	_apply_world(SceneRouter.current_world)


func _process(delta: float) -> void:
	_island_phase = fposmod(_island_phase + delta * 0.9, TAU)
	_update_deck_positions()
	if _surface_sky.visible and not _sky_presented and _surface_sky.stream_position > 0.035:
		_sky_presented = true
		_sky_fade = create_tween()
		_sky_fade.tween_property(_surface_sky, "modulate:a", 1.0, 0.14)
	if _inner_deck.visible:
		for walker: Sprite2D in _inner_walkers:
			walker.z_index = _ground_depth(walker.position.y)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"shift_world"):
		get_viewport().set_input_as_handled()
		SceneRouter.shift_map_world()
	elif not UIManager.has_modal() and not SceneRouter.is_changing_scene():
		if event is InputEventKey and event.physical_keycode == KEY_HOME and event.pressed and not event.echo:
			get_viewport().set_input_as_handled()
			_end_pan()
			_zoom_at(1.0, size * 0.5)


func _input(event: InputEvent) -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		_end_pan()
		return
	if _pan_button != MOUSE_BUTTON_NONE and _handle_pan(event):
		get_viewport().set_input_as_handled()
		return
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered and _hud.is_ancestor_of(hovered):
		return
	var cursor := _map_cursor(mouse.position)
	if not Rect2(Vector2.ZERO, size).has_point(cursor):
		return
	match mouse.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			get_viewport().set_input_as_handled()
			var step := ZOOM_STEP if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else -ZOOM_STEP
			var ticks := clampf(mouse.factor, 0.15, 2.0) if mouse.factor > 0.0 else 1.0
			_zoom_at(clampf(_zoom_goal + step * ticks, 1.0, MAX_ZOOM), cursor)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if _map_zoom > 1.0:
				get_viewport().set_input_as_handled()
				_begin_pan(mouse.button_index, cursor)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_end_pan()


func _exit_tree() -> void:
	_end_pan()


func _begin_pan(button: MouseButton, cursor: Vector2) -> void:
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_goal = _map_zoom
	_pan_button = button
	_pan_cursor = cursor
	Input.set_default_cursor_shape(Input.CURSOR_DRAG)


func _handle_pan(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == _pan_button and not event.pressed:
			_end_pan()
		return true
	if event is InputEventMouseMotion:
		var expected := MOUSE_BUTTON_MASK_RIGHT if _pan_button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_MIDDLE
		if (event.button_mask & expected) == 0:
			_end_pan()
			return false
		var cursor: Vector2 = _map_cursor(event.position)
		var offset := _bounded_offset(_map_offset + cursor - _pan_cursor, _map_zoom)
		_apply_map_transform(Vector3(offset.x, offset.y, _map_zoom))
		_pan_cursor = cursor
		return true
	return false


func _end_pan() -> void:
	if _pan_button == MOUSE_BUTTON_NONE:
		return
	_pan_button = MOUSE_BUTTON_NONE
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _map_cursor(global_point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * global_point


func _apply_world(world: int) -> void:
	var inner := world == SceneRouter.World.INNER
	_end_pan()
	_surface_background.visible = not inner
	_surface_sky.visible = not inner
	_inner_sky.visible = inner
	_inner_deck.visible = inner
	_inner_pedestrians.process_mode = Node.PROCESS_MODE_INHERIT if inner else Node.PROCESS_MODE_DISABLED
	if _sky_fade:
		_sky_fade.kill()
	_sky_presented = false
	_surface_sky.modulate.a = 0.0
	_port.set_active(not inner)
	if inner:
		_surface_sky.stop()
	else:
		_surface_sky.play()
	_hud.set_location("空港聚落", inner, true)
	_refresh_chapter_three_entrance()


func _refresh_chapter_three_entrance() -> void:
	_inner_library.visible = GameSession.is_mirror_entrance_open()


func _match_facility_input_order() -> void:
	var back_to_front := _hotspots.duplicate()
	# Controls use tree order for mouse picking, independently of z_index.
	back_to_front.sort_custom(func(a: FacilityHotspot, b: FacilityHotspot) -> bool:
		return a.z_index < b.z_index
	)
	for index in back_to_front.size():
		_facilities.move_child(back_to_front[index], index)


func _ground_depth(ground_y: float) -> int:
	return roundi(ground_y * GROUND_DEPTH_STEPS)


func _zoom_at(target: float, cursor: Vector2) -> void:
	if is_equal_approx(target, _zoom_goal):
		return
	_zoom_goal = target
	if _zoom_tween:
		_zoom_tween.kill()
	var offset := cursor + (_map_offset - cursor) * target / _map_zoom
	offset = _bounded_offset(offset, target)
	_zoom_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var start := Vector3(_map_offset.x, _map_offset.y, _map_zoom)
	var finish := Vector3(offset.x, offset.y, target)
	_zoom_tween.tween_method(_apply_map_transform, start, finish, 0.16)


func _bounded_offset(offset: Vector2, zoom: float) -> Vector2:
	return offset.clamp(size * (1.0 - zoom), Vector2.ZERO)


func _apply_map_transform(view: Vector3) -> void:
	_map_zoom = view.z
	_map_offset = _bounded_offset(Vector2(view.x, view.y), _map_zoom)
	SceneRouter.map_view = Vector3(_map_offset.x, _map_offset.y, _map_zoom)
	var map_scale := Vector2.ONE * _map_zoom
	_port.scale = map_scale
	_inner_deck.scale = map_scale * INNER_DECK_SCALE
	_update_deck_positions()
	_map_controls.visible = _map_zoom > 1.01


func _update_deck_positions() -> void:
	var bob := Vector2(0.0, ISLAND_BOB_HEIGHT * sin(_island_phase))
	_port.position = _map_offset + (SURFACE_CENTER_OFFSET + bob) * _map_zoom
	_inner_deck.position = _map_offset + (INNER_CENTER_OFFSET + bob) * _map_zoom


func _on_facility_selected(facility_id: StringName, _display_name: String) -> void:
	if UIManager.has_modal():
		return
	if facility_id == &"mirror" and not GameSession.is_mirror_entrance_open():
		GameSession.show_feedback("住宅将在第三章开放。")
		return
	if facility_id == SceneRouter.STATION and SceneRouter.current_world == SceneRouter.World.SURFACE:
		GameSession.open_surface_station()
	else:
		SceneRouter.open_facility(facility_id)
