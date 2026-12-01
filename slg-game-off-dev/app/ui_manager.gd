extends CanvasLayer

signal modal_stack_changed

var _input_handlers: Dictionary[Control, Callable] = {}
var _previous_focus: Dictionary[Control, WeakRef] = {}
var _shift_pending := false

@onready var _modal_layer: Control = $ModalLayer


func mount_modal(view: Control, handle_input: Callable) -> void:
	_input_handlers[view] = handle_input
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		_previous_focus[view] = weakref(focus)
	_modal_layer.add_child(view)
	modal_stack_changed.emit()


func unmount_modal(view: Control) -> void:
	var was_top := _modal_layer.get_child(-1) == view
	var previous: WeakRef = _previous_focus.get(view)
	_previous_focus.erase(view)
	_input_handlers.erase(view)
	_modal_layer.remove_child(view)
	modal_stack_changed.emit()
	if was_top and previous != null:
		var top_id := _modal_layer.get_child(-1).get_instance_id() if has_modal() else 0
		_restore_modal_focus.call_deferred(previous, top_id)


func has_modal(ignored_modal: Control = null) -> bool:
	var modal_count := _modal_layer.get_child_count()
	if ignored_modal != null and ignored_modal.get_parent() == _modal_layer:
		modal_count -= 1
	return modal_count > 0


func _input(event: InputEvent) -> void:
	_track_shift_key(event)
	if not has_modal():
		if event.is_action(&"gameplay_operate") and not SceneRouter.is_changing_scene():
			get_viewport().set_input_as_handled()
			var hud := get_tree().get_first_node_in_group(&"game_hud")
			if hud != null and hud.is_task_drawer_open():
				return
			var scene := get_tree().current_scene
			if not get_tree().paused and event.is_action_pressed(&"gameplay_operate") and not event.is_echo() and scene != null and scene.has_method(&"operate_here"):
				scene.call(&"operate_here")
		return

	var top_modal := _modal_layer.get_child(-1) as Control
	var handle_input := _input_handlers[top_modal]
	if handle_input.is_valid() and handle_input.call(event):
		get_viewport().set_input_as_handled()
	elif handle_focus_traversal(event, top_modal):
		get_viewport().set_input_as_handled()


func handle_focus_traversal(event: InputEvent, scope: Control) -> bool:
	var backwards := event.is_action_pressed(&"ui_focus_prev")
	if not backwards and not event.is_action_pressed(&"ui_focus_next"):
		return false
	_shift_pending = false
	var stops: Array[Control] = []
	for control: Control in scope.find_children("*", "Control", true, false):
		if control.focus_mode != Control.FOCUS_ALL or not control.is_visible_in_tree():
			continue
		if control is BaseButton and control.disabled:
			continue
		stops.append(control)
	if not stops.is_empty():
		var index := stops.find(get_viewport().gui_get_focus_owner())
		if index == -1:
			stops[-1 if backwards else 0].grab_focus()
		else:
			stops[posmod(index + (-1 if backwards else 1), stops.size())].grab_focus()
	return true


func _restore_modal_focus(previous: WeakRef, top_id: int) -> void:
	var top := _modal_layer.get_child(-1) as Control if has_modal() else null
	if (top.get_instance_id() if top != null else 0) != top_id or get_viewport().gui_get_focus_owner() != null:
		return
	var focus := previous.get_ref() as Control
	if focus != null and focus.is_visible_in_tree() and (top == null or top.is_ancestor_of(focus)):
		focus.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_shift_pending = false


func _track_shift_key(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_shift_pending = false
	if not event is InputEventKey or event.echo:
		return
	if event.keycode != KEY_SHIFT and event.physical_keycode != KEY_SHIFT:
		if event.pressed:
			_shift_pending = false
		return
	if event.pressed:
		_shift_pending = not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed)
		return
	if _shift_pending and not SceneRouter.is_changing_scene():
		# Commit only when Shift is released alone, so Shift+Tab remains keyboard navigation.
		var flip := InputEventAction.new()
		flip.action = &"shift_world"
		flip.pressed = true
		get_viewport().push_input.call_deferred(flip)
	_shift_pending = false
