extends Control

const GameHUD := preload("res://views/hud/game_hud.gd")
const Art := preload("res://views/ui/ui_art.gd")
const SurfacePort := preload("res://views/map/surface_port.gd")
const FacilityHotspot := preload("res://views/map/facility_hotspot.gd")
const ChimneySmoke := preload("res://views/map/chimney_smoke.gd")
const INNER_PEDESTRIAN_SCALE := 640.0 / 768.0
const MAX_ZOOM := 1.65
const ZOOM_STEP := 0.16
const DECK_LAYER := -2048
const GROUND_DEPTH_STEPS := 4.0
const INNER_DECK_SCALE := 1.335
# Center the visible island art below the HUD at the default zoom.
const SURFACE_CENTER_OFFSET := Vector2(-72.0, 2.0)
const INNER_CENTER_OFFSET := Vector2(320.0, 200.0) - Vector2(376.0, 202.0) * INNER_DECK_SCALE
const SURFACE_BOB_RATE := TAU / 7.2
const INNER_BOB_RATE := TAU / 10.8
const CLOUD_SCROLL_RATES := Vector2(0.0055, 0.011)

# Retain the map's animation positions when leaving for a facility or a cutaway.
static var _surface_phase := 0.0
static var _inner_phase := 0.0
static var _cloud_scroll: Array[Vector2] = [Vector2.ZERO, Vector2(0.0, 0.08)]

@onready var _sky_material := $Sky.material as ShaderMaterial
@onready var _port: SurfacePort = $SurfacePort
@onready var _inner_deck: Control = $InnerDeck
@onready var _inner_pedestrians: Node2D = $InnerDeck/Island/Pedestrians
@onready var _inner_walkers := _inner_pedestrians.get_children()
@onready var _surface_smoke: ChimneySmoke = $SurfacePort/ChimneySmoke
@onready var _inner_smoke: ChimneySmoke = $InnerDeck/Facilities/InnerStation/ChimneySmoke
@onready var _facilities: Control = $InnerDeck/Facilities
@onready var _hud: GameHUD = $GameHUD
@onready var _map_controls: Label = $MapControls
@onready var _hotspots := _facilities.get_children().filter(func(child: Node) -> bool: return child is FacilityHotspot)

var _map_zoom := 1.0
var _zoom_goal := 1.0
var _map_offset := Vector2.ZERO
var _zoom_tween: Tween
var _pan_button: MouseButton = MOUSE_BUTTON_NONE
var _pan_cursor := Vector2.ZERO
var _walker_min_depths: Dictionary[Sprite2D, int] = {}
var _objective_entrance: Control
var _objective_anchor := Vector2.ZERO
var _objective_pin: Node2D
var _facility_label: PanelContainer
var _facility_label_text: Label
var _active_world := SceneRouter.World.SURFACE
var _world_wind: Array[float] = [0.0, 0.0]
var _weather_strength := 0.0


func _ready() -> void:
	$Sky.z_index = DECK_LAYER - 1
	_port.z_index = DECK_LAYER
	_inner_deck.z_index = DECK_LAYER
	for hotspot: FacilityHotspot in _hotspots:
		hotspot.z_index = _ground_depth(hotspot.ground_y() / INNER_PEDESTRIAN_SCALE)
		hotspot.name_tag.self_modulate.a = 0.0
	_match_facility_input_order()
	for walker: Sprite2D in _inner_walkers:
		if walker.has_meta(&"foreground_of"):
			var landmark := get_node(walker.get_meta(&"foreground_of")) as FacilityHotspot
			# This diagonal patrol follows the front aisle, beside the library's raised base.
			_walker_min_depths[walker] = landmark.z_index + 1
	_update_walker_depth()
	# Read each walker's updated transform after its group animates it.
	process_priority = 1
	SceneRouter.world_changed.connect(_apply_world)
	GameSession.state_changed.connect(_refresh_objective_pin)
	GameSession.state_changed.connect(_refresh_weather)
	DialogueSystem.dialogue_visibility_changed.connect(_update_map_controls)
	_hud.shift_requested.connect(SceneRouter.shift_map_world)
	_port.facility_selected.connect(_on_facility_selected.bind(""))
	_objective_pin = Node2D.new()
	_objective_pin.name = "ObjectivePin"
	_objective_pin.z_index = -2
	_objective_pin.draw.connect(_draw_objective_pin)
	add_child(_objective_pin)
	_create_facility_label()
	_apply_map_transform(SceneRouter.map_view)
	_zoom_goal = _map_zoom
	_apply_world(SceneRouter.current_world)


func _process(delta: float) -> void:
	var frame_time := minf(delta, 0.05)
	_surface_phase = fposmod(_surface_phase + frame_time * SURFACE_BOB_RATE, TAU)
	_inner_phase = fposmod(_inner_phase + frame_time * INNER_BOB_RATE, TAU)
	_update_deck_positions()
	_weather_strength = lerpf(_weather_strength, _world_wind[_active_world], 1.0 - exp(-frame_time * 3.0))
	var cloud_speed := 0.55 + _weather_strength * 1.20
	_cloud_scroll[_active_world] = (_cloud_scroll[_active_world] + CLOUD_SCROLL_RATES * frame_time * cloud_speed).posmod(1.0)
	_update_sky()
	if _inner_deck.visible:
		_update_walker_depth()
	_update_objective_pin()
	_update_facility_label()


func _create_facility_label() -> void:
	_facility_label = PanelContainer.new()
	_facility_label.name = "FacilityLabel"
	_facility_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facility_label.z_index = -1
	_facility_label.theme = _hud.theme
	_facility_label_text = Label.new()
	_facility_label_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facility_label_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_facility_label_text.add_theme_font_size_override(&"font_size", 11)
	_facility_label.add_child(_facility_label_text)
	add_child(_facility_label)
	_facility_label.hide()


func _update_facility_label() -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene() or _hud.is_task_drawer_open() or _pan_button != MOUSE_BUTTON_NONE:
		_facility_label.hide()
		return
	var source: Control
	var hovered := get_viewport().gui_get_hovered_control()
	var candidates: Array = _hotspots if _active_world == SceneRouter.World.INNER else _port.entrances()
	for target: Control in candidates:
		var named := (target as FacilityHotspot).name_tag.visible if target is FacilityHotspot else bool(target.call(&"shows_name"))
		if named and (source == null or target == hovered):
			source = target
	if source == null:
		_facility_label.hide()
		return
	_facility_label_text.text = tr(source.get("display_name"))
	_facility_label.size = _facility_label.get_combined_minimum_size()
	var bounds := Rect2(Vector2(6, 6), size - Vector2(12, 12))
	var footprint: Rect2 = source.get_global_transform() * Rect2(Vector2.ZERO, source.size)
	var midpoint := footprint.get_center()
	if not bounds.has_point(midpoint):
		_facility_label.hide()
		return
	var gaps := _hud.map_overlay_exclusions()
	if _map_controls.visible:
		gaps.append(_map_controls.get_global_rect().grow(4.0))
	var box := _facility_label.size
	for candidate: Vector2 in [
		Vector2(midpoint.x - box.x * 0.5, footprint.position.y - box.y - 5.0),
		Vector2(footprint.end.x + 5.0, midpoint.y - box.y * 0.5),
		Vector2(footprint.position.x - box.x - 5.0, midpoint.y - box.y * 0.5),
		Vector2(midpoint.x - box.x * 0.5, footprint.end.y + 5.0),
	]:
		var rect := Rect2(candidate.clamp(bounds.position, bounds.end - box), box)
		if not footprint.intersects(rect) and not gaps.any(func(exclusion: Rect2) -> bool: return exclusion.intersects(rect)):
			_facility_label.position = rect.position.round()
			_facility_label.show()
			return
	_facility_label.hide()


func _update_walker_depth() -> void:
	for walker: Sprite2D in _inner_walkers:
		var depth := _ground_depth(walker.position.y)
		var target := maxi(depth, _walker_min_depths.get(walker, depth))
		if walker.z_index != target:
			walker.z_index = target


func _unhandled_key_input(event: InputEvent) -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return
	if event.is_action_pressed(&"shift_world"):
		get_viewport().set_input_as_handled()
		SceneRouter.shift_map_world()
	elif event is InputEventKey and event.physical_keycode == KEY_HOME and event.pressed and not event.echo:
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
	_active_world = world
	var info := "info/" + Art.world_folder(inner) + "/"
	Art.panel(_facility_label, info + "float_tooltip", 5.0, Vector4(8, 3, 8, 3))
	_facility_label_text.add_theme_color_override(&"font_color", Art.INNER_LIGHT if inner else Art.INK)
	_refresh_weather()
	_weather_strength = _world_wind[world]
	_sky_material.set_shader_parameter(&"inner_world", inner)
	_update_sky()
	_inner_deck.visible = inner
	_inner_deck.process_mode = Node.PROCESS_MODE_INHERIT if inner else Node.PROCESS_MODE_DISABLED
	_port.set_active(not inner)
	_hud.set_location(SceneRouter.world_name(world), inner, true)
	_refresh_objective_pin()


func _refresh_weather() -> void:
	_world_wind[SceneRouter.World.SURFACE] = 1.0 if GameSession.map_weather(SceneRouter.World.SURFACE) == "windy" else 0.12
	_world_wind[SceneRouter.World.INNER] = 0.76 if GameSession.map_weather(SceneRouter.World.INNER) == "mist" else 0.10
	_surface_smoke.set_wind(_world_wind[SceneRouter.World.SURFACE])
	_inner_smoke.set_wind(_world_wind[SceneRouter.World.INNER] * 0.57)


func _update_sky() -> void:
	_sky_material.set_shader_parameter(&"cloud_scroll", _cloud_scroll[_active_world])
	_sky_material.set_shader_parameter(&"weather_strength", _weather_strength)


func _refresh_objective_pin() -> void:
	_objective_entrance = null
	var objective := GameSession.main_objective()
	if objective.get("destination_world", -1) == SceneRouter.current_world:
		var facility: StringName = objective["destination"]
		if SceneRouter.current_world == SceneRouter.World.INNER:
			for hotspot: FacilityHotspot in _hotspots:
				if hotspot.facility_id == facility:
					_objective_entrance = hotspot
					break
		else:
			_objective_entrance = _port.entrance_for(facility)
		if is_instance_valid(_objective_entrance):
			_objective_anchor = _objective_entrance.call(&"guide_anchor")
	_objective_pin.queue_redraw()
	_update_objective_pin()


func _update_objective_pin() -> void:
	var show_pin := is_instance_valid(_objective_entrance) and not UIManager.has_modal() and not SceneRouter.is_changing_scene() and not _hud.is_task_drawer_open()
	_objective_pin.visible = show_pin
	if not show_pin:
		return
	var target := _objective_entrance.get_global_transform() * _objective_anchor
	var drift := sin(_surface_phase * 2.0) * 1.6
	_objective_pin.global_position = target + Vector2(0.0, -8.0 + drift)


func _draw_objective_pin() -> void:
	var ink := Color("#c8b4ff") if SceneRouter.current_world == SceneRouter.World.INNER else Color("#ffd680")
	var edge := PackedVector2Array([Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0), Vector2(0, -8)])
	_objective_pin.draw_colored_polygon(edge.slice(0, 4), Color("#252139"))
	_objective_pin.draw_polyline(edge, ink, 1.0, true)
	_objective_pin.draw_line(Vector2(0, -4), Vector2(0, 1), ink, 2.0)
	_objective_pin.draw_rect(Rect2(-1, 3, 2, 2), ink)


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
	_update_map_controls()


func _update_map_controls() -> void:
	_map_controls.visible = _map_zoom > 1.01 and not DialogueSystem.is_open()


func _update_deck_positions() -> void:
	var surface_bob := Vector2(0.0, 6.0 * sin(_surface_phase))
	var inner_sway := Vector2(0.85 * sin(_inner_phase + 0.65), 2.25 * sin(_inner_phase))
	_port.position = _map_offset + (SURFACE_CENTER_OFFSET + surface_bob) * _map_zoom
	# The island, portals, residents and input regions share one continuous transform.
	_inner_deck.position = _map_offset + (INNER_CENTER_OFFSET + inner_sway) * _map_zoom
	_port.track_island_motion(_surface_phase)


func _on_facility_selected(facility_id: StringName, _display_name: String) -> void:
	if UIManager.has_modal() or SceneRouter.is_changing_scene():
		return
	if facility_id == &"mirror" and not GameSession.is_mirror_entrance_open():
		var facility_name := "图书馆" if SceneRouter.current_world == SceneRouter.World.INNER else "住宅"
		GameSession.show_feedback(tr("%s的门暂时关着。") % tr(facility_name))
		return
	if facility_id == SceneRouter.STATION:
		if not GameSession.open_early_facility(SceneRouter.STATION):
			GameSession.show_feedback(tr("%s目前没有新消息。可在任务簿查看下一步。") % tr(SceneRouter.location_name(facility_id, SceneRouter.current_world)))
	else:
		SceneRouter.open_facility(facility_id)
