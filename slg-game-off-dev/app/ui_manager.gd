extends CanvasLayer

signal modal_stack_changed

var _input_handlers: Dictionary[Control, Callable] = {}

@onready var _modal_layer: Control = $ModalLayer


func mount_modal(view: Control, handle_input: Callable) -> void:
	_input_handlers[view] = handle_input
	_modal_layer.add_child(view)
	modal_stack_changed.emit()


func unmount_modal(view: Control) -> void:
	_input_handlers.erase(view)
	_modal_layer.remove_child(view)
	modal_stack_changed.emit()


func has_modal(ignored_modal: Control = null) -> bool:
	var modal_count := _modal_layer.get_child_count()
	if ignored_modal != null and ignored_modal.get_parent() == _modal_layer:
		modal_count -= 1
	return modal_count > 0


func _input(event: InputEvent) -> void:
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
