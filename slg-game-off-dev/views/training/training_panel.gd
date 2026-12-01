extends Control

signal solved
signal exited
signal draft_changed(draft: Dictionary)

const Art := preload("res://views/ui/ui_art.gd")
const Rules := preload("res://views/training/training_rules.gd")
const Instrument := preload("res://views/training/training_instrument.gd")
const Layout := preload("res://views/training/training_layout.gd")
const ICONS := {
	"part": ["repair/part_blade", "repair/part_gear", "repair/part_washer"],
	"tool": ["repair/tool_wrench", "repair/tool_hammer", "repair/tool_screwdriver"],
	"dish": ["meal/stew", "meal/grilled", "meal/cold_salad", "meal/noodle_soup"],
	"seasoning": ["meal/sea_salt", "meal/chili_oil", "meal/aromatic_vinegar", "meal/no_seasoning"],
	"spell": ["spells/calm_wind_unlocked", "spells/growth_unlocked", "spells/sleep_unlocked", "spells/clear_sky_unlocked", "spells/gentle_rain_unlocked", "rhythm/center_gear"],
	"base": ["alchemy/materials/mist_bell_unlocked", "alchemy/materials/sleepwort_unlocked", "alchemy/materials/mist_dew_grass_unlocked"],
	"sample": ["alchemy/material_none_icon", "alchemy/materials/blackwater_sample_unlocked", "alchemy/materials/star_berry_unlocked"],
	"catalyst": ["alchemy/materials/bitter_gall_unlocked", "alchemy/materials/mooncap_unlocked", "alchemy/materials/frost_crystal_unlocked"],
}
const TRAY_EMBLEMS := {
	"base": "base", "sample": "surface", "catalyst": "modifier",
}
const REPAIR_CHOICE_ART := {
	"传动齿轮": "repair/part_gear",
	"密封垫圈": "repair/part_washer",
	"轴承": "repair/part_washer",
	"支架转轴": "training/repair-pin",
	"固定卡扣": "training/repair-pin",
	"固定螺栓": "training/repair-pin",
	"传动链条": "",
	"扳手": "repair/tool_wrench",
	"螺丝刀": "repair/tool_screwdriver",
	"锤子": "repair/tool_hammer",
	"钳子": "",
}
const GUIDE := {
	&"repair": "根据新的症状调整零件与工具，然后再次检修。",
	&"meal": "听听船员怎么说，根据他的反馈调整餐食。",
	&"ritual": "按空格或点击「引导符文」。错过时机可重试，已点亮的符文会保留。",
	&"alchemy": "更换材料时，观察光点向哪里移动。表之质也可以不添加。",
}
const COMPLETION_BEATS := {&"repair": 0.48, &"meal": 0.55, &"ritual": 0.56, &"alchemy": 0.70}

@export var ritual_ready_style: StyleBox

@onready var _title: Label = %TrainingTitle
@onready var _case_title: Label = %CaseTitle
@onready var _case_text: Label = %CaseText
@onready var _instrument: Instrument = %Instrument
@onready var _choices: Control = %Choices
@onready var _guide: Label = %Guide
@onready var _status: Label = %TrainingStatus
@onready var _feedback: Label = %TrainingFeedback
@onready var _primary: Button = %PrimaryAction
@onready var _inspect: Button = %Inspect
@onready var _exit_button: Button = %ExitTraining

var _exercise: StringName
var _lesson: Dictionary
var _draft: Dictionary
var _ritual_phase := 0.0
var _ritual_running := false
var _ritual_failed := false
var _ritual_armed := false
var _done := false
var _feedback_tween: Tween
var _preview_button: Button
var _before_attempt: Callable
var _ritual_board_visible := false
var _fault_buttons: Array[Button] = []
var _fault_caption := ""
var _stamp_tween: Tween
var _completion_beat: Tween


func _ready() -> void:
	get_tree().call_group(&"game_hud", &"close_work_record")
	set_process(false)
	_primary.pressed.connect(_perform)
	_inspect.pressed.connect(_inspect_fan)
	_exit_button.pressed.connect(_leave)


func setup(exercise: StringName, draft: Dictionary, config: Dictionary = {}) -> void:
	if _stamp_tween != null:
		_stamp_tween.kill()
	if _completion_beat != null:
		_completion_beat.kill()
	_exercise = exercise
	_lesson = Rules.LESSONS.get(exercise, {}).duplicate(true)
	_lesson.merge(config, true)
	_before_attempt = config.get("before_attempt", Callable())
	_draft = {}
	_done = false
	_ritual_running = false
	_ritual_failed = false
	_ritual_board_visible = false
	set_process(false)
	if is_instance_valid(_preview_button):
		_preview_button.get_parent().remove_child(_preview_button)
		_preview_button.queue_free()
		_preview_button = null
	_primary.icon = null
	_case_text.add_theme_font_size_override(&"font_size", 12)
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_primary.disabled = _lesson.is_empty()
	_primary.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS if exercise == &"ritual" else BaseButton.ACTION_MODE_BUTTON_RELEASE
	_exit_button.disabled = false
	_inspect.disabled = false
	for parent: Control in [_choices, %IngredientTrays]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	if _lesson.is_empty():
		_set_feedback("现在还不能这样做。", true)
		return

	_instrument.reset_visuals()
	_instrument.exercise = exercise
	_instrument.repair_device = _repair_device()
	_instrument.inspected = false
	_feedback.text = ""
	_skin_training()
	_title.text = _lesson["title"]
	_case_title.text = _lesson["case"]
	_case_text.tooltip_text = _lesson["brief"]
	if exercise == &"ritual":
		_title.text = "法术配方"
		_case_title.text = _lesson["title"]
	elif exercise == &"repair":
		_title.text = "维修工单 · " + String(_lesson["title"])
		_case_title.text = "当前故障"
	elif exercise == &"meal":
		_case_title.text = _lesson["case"]
	elif exercise == &"alchemy":
		var extended_note: bool = _lesson["brief"].length() > 48
		var drink := _is_drink()
		Layout.alchemy_context(self, extended_note, drink)
		if extended_note:
			_case_text.add_theme_font_size_override(&"font_size", 11)
		_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_primary.text = _lesson["action"]
	_guide.text = _lesson.get("guide", GUIDE[exercise])
	_inspect.visible = exercise == &"repair"
	_inspect.text = "观察设备"
	_case_text.text = _lesson["brief"]
	_fault_caption = ""
	_setup_fault_cards()
	if exercise == &"repair" and draft.get("inspected") == true:
		_draft["inspected"] = true
		_show_observation()
	if exercise == &"ritual":
		var progress := _valid_index(draft.get("ritual_hits"), Rules.RUNES)
		_draft["ritual_hits"] = maxi(0, progress)
	if exercise == &"alchemy" and not _is_drink():
		_add_alchemy_preview()
	for row: Dictionary in _lesson["options"]:
		var field: String = row["id"]
		var selected := _valid_index(draft.get(field, 0 if field == "sample" else -1), row["choices"].size())
		if selected >= 0:
			_draft[field] = selected
		_build_choice_row(row, _draft.get(field, -1))
	_refresh_instrument(false)
	_set_feedback("")
	if _inspect.visible and not _draft.has("inspected"):
		_inspect.grab_focus()
	elif _ritual_board_visible:
		_primary.grab_focus()
	else:
		var first_choice := _choices.find_child("Choice_*_0", true, false) as Button
		if first_choice != null:
			first_choice.grab_focus()
		else:
			_primary.grab_focus()

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _is_drink() -> bool:
	return _exercise == &"alchemy" and _lesson.get("drink", false)


func handle_input(event: InputEvent) -> bool:
	if event.is_action(&"shift_world"):
		if event.is_action_pressed(&"shift_world"):
			_set_feedback("现在还不能这样做。请先暂离当前操作。", true)
		return true
	if _ritual_running and event.is_action(&"ui_accept"):
		if event.is_action_pressed(&"ui_accept"):
			_strike_rune()
		return true
	return false


func _process(delta: float) -> void:
	_ritual_phase += delta / Rules.RITUAL_PERIOD
	if _ritual_phase > _next_beat() + Rules.RITUAL_WINDOW:
		_miss_rune("光标已经掠过符文。")
	_refresh_instrument()


func _skin_training() -> void:
	Layout.paint(self, _exercise)
	_choices.show()
	match _exercise:
		&"repair":
			var fault: String = {
				&"fan": "fault_blade_dent",
				&"valve": "fault_pipe_leak",
				&"mirror": "part_washer",
			}.get(_instrument.repair_device, "part_gear")
			_skin_fault_button(_inspect, fault)
			Art.button(_primary, ["training/repair-action-normal", "training/repair-action-hover", "training/repair-action-pressed"], 0, Vector4.ZERO)
			Art.button_text(_primary, Art.TEXT_LIGHT)
		&"meal":
			var art := "training/meal-serve-"
			Art.button(_primary, [art + "idle", art + "hover", art + "pressed", art + "disabled"], 0, Vector4(27, 0, 0, 12))
			Art.button_text(_primary, Layout.DAY_INK)
		&"alchemy":
			_skin_alchemy_button(_primary, "brew", "normal", 27)
		&"ritual":
			Art.button_family(_primary, "info/inner/button_")
			Art.button_text(_primary, Art.INNER_LIGHT)


func _repair_device() -> StringName:
	var title: String = _lesson.get("title", "")
	if title.begins_with("便携镜框"):
		return &"mirror"
	if title == "蒸汽设备故障检修":
		return &"valve"
	if title == "货运升降台检修":
		return &"cargo"
	if title.begins_with("传动") or title == "飞艇航行稳定性维护":
		return &"drive"
	return &"fan"


func _setup_fault_cards() -> void:
	for button in _fault_buttons:
		button.hide()
		button.queue_free()
	_fault_buttons.clear()
	if _exercise != &"repair":
		return
	var cards: Array = _lesson.get("fault_cards", [])
	if cards.is_empty():
		return
	_feedback.position.y = 229
	_feedback.size.y = 57
	var first_position := _inspect.position
	var card_size := _inspect.size
	for index in cards.size():
		var card: Dictionary = cards[index]
		var label: String = card["title"]
		var position_at := first_position + Vector2(0, 65 * index)
		if card["current"]:
			_inspect.position = position_at
			_inspect.text = label
			_inspect.tooltip_text = "观察" + label
			_fault_caption = label
		else:
			var button := Button.new()
			button.position = position_at
			button.size = card_size
			button.text = label + (" · 已修" if card["solved"] else "")
			button.tooltip_text = button.text
			button.disabled = card["solved"]
			_inspect.get_parent().add_child(button)
			_skin_fault_button(button, "part_washer" if index == 1 else "part_gear")
			button.pressed.connect(card["activate"])
			_fault_buttons.append(button)


func _skin_fault_button(button: Button, icon_key: String) -> void:
	var art := "training/repair-fault-"
	Art.button(button, [art + "idle", art + "selected", art + "selected"], 0, Vector4(9, 0, 4, 0))
	Art.button_text(button, Layout.DAY_INK)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = Art.texture("repair/" + icon_key)
	button.expand_icon = true
	button.add_theme_constant_override(&"icon_max_width", 42)


func _add_alchemy_preview() -> void:
	_preview_button = Button.new()
	_preview_button.text = "光谱"
	_preview_button.tooltip_text = "预览光谱"
	_preview_button.custom_minimum_size = Vector2(55, 30)
	_preview_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skin_alchemy_button(_preview_button, "preview", "ready", 25)
	_preview_button.pressed.connect(func() -> void:
		_instrument.clear_reaction()
		_instrument.pulse_spectrum()
		_set_feedback("光谱已更新。")
	)
	_primary.get_parent().add_child(_preview_button)
	_preview_button.position = Vector2(364, 300)
	_preview_button.size = Vector2(62, 31)


func _skin_alchemy_button(button: Button, item: String, normal_state: String, icon_width: int) -> void:
	var icon_prefix := "alchemy/" + item + "_"
	Art.button_family(button, "info/inner/button_", 5, Vector4(7, 4, 8, 4))
	Art.button_text(button, Art.INNER_LIGHT, Color("#b6adca"))
	button.expand_icon = true
	button.add_theme_constant_override(&"icon_max_width", icon_width)
	button.icon = Art.texture(icon_prefix + normal_state)
	button.button_down.connect(func() -> void:
		button.icon = Art.texture(icon_prefix + "pressed")
	)
	button.button_up.connect(func() -> void:
		button.icon = Art.texture(icon_prefix + (normal_state if not button.disabled else "disabled"))
	)


func _build_choice_row(row: Dictionary, selected: int) -> void:
	var field: String = row["id"]
	var bounds := Layout.choice_space(_exercise, field, _choices.get_child_count(), _lesson["options"].size())
	var row_control := Control.new()
	row_control.name = "Row_" + field
	row_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.add_child(row_control)
	row_control.position = bounds.position
	row_control.size = bounds.size
	var count: int = row["choices"].size()
	var icons: Array = row.get("icons", ICONS.get(field, []))
	var tile_size := bounds.size
	var stride := Vector2.ZERO
	var space := Vector2.ZERO
	match _exercise:
		&"repair":
			var title_key := "training/repair-part-title" if field == "part" else "training/repair-tool-title"
			_add_texture(row_control, title_key, Rect2(0, 0, 64, 21))
			_add_caption(row_control, row["label"], Rect2(24, 2, 35, 15), Art.TEXT_LIGHT, 10)
			tile_size = Vector2(45, 61)
			stride = Vector2(48, 0)
			space.y = 28
		&"meal":
			tile_size = Vector2(77, 78) if field == "dish" else Vector2(54, 53)
			stride = Vector2(85, 0) if field == "dish" else Vector2(63, 0)
		&"ritual":
			tile_size = Vector2(206, 48 if count <= 5 else 40)
			stride = Vector2(0, 53 if count <= 5 else 44)
		&"alchemy":
			var tray := Panel.new()
			tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
			%IngredientTrays.add_child(tray)
			tray.position = bounds.position
			tray.size = bounds.size
			Art.panel(tray, "alchemy/material_tray", 5, Vector4.ZERO)
			_add_texture(row_control, "alchemy/tray_label_plate", Rect2(4, 2, 50, bounds.size.y - 4))
			if field in TRAY_EMBLEMS:
				var emblem := "alchemy/titles/" + String(TRAY_EMBLEMS[field]) + "_emblem"
				_add_texture(row_control, emblem, Rect2(13, 4, 31, bounds.size.y - 17))
			_add_caption(row_control, row["label"], Rect2(4, bounds.size.y - 16, 50, 14), Art.TEXT_LIGHT, 10)
			%IngredientTrays.show()
			var width := minf(52, (bounds.size.x - 80) / maxi(1, count))
			tile_size = Vector2(width, bounds.size.y - 5.0)
			stride = Vector2(width + (16 if count <= 3 else 3), 0)
			space = Vector2(69, 2)
	var group := ButtonGroup.new()
	for index in count:
		var button := Button.new()
		button.name = "Choice_%s_%d" % [field, index]
		button.tooltip_text = row["choices"][index]
		button.toggle_mode = true
		button.button_group = group
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.set_pressed_no_signal(index == selected)
		button.pressed.connect(_select.bind(field, index))
		row_control.add_child(button)
		var icon := "" if index >= icons.size() else String(icons[index])
		if _exercise == &"repair":
			icon = REPAIR_CHOICE_ART.get(button.tooltip_text, icon)
		var slot := index
		if _exercise == &"meal" and count == 4:
			var order := ["meal/stew", "meal/noodle_soup", "meal/cold_salad", "meal/grilled"] if field == "dish" else [
				"meal/chili_oil", "meal/aromatic_vinegar", "meal/sea_salt", "meal/no_seasoning"
			]
			var authored_slot := order.find(icon)
			if authored_slot >= 0:
				slot = authored_slot
		button.position = space + stride * slot
		_skin_choice(button, tile_size, icon)
		button.size = tile_size


func _skin_choice(button: Button, tile_size: Vector2, icon: String) -> void:
	var normal := ""
	var selected := ""
	var ink := Layout.DAY_INK
	var caption := button.tooltip_text
	var caption_box := Rect2(0, tile_size.y - 17, tile_size.x, 15)
	var icon_box := Rect2(4, 4, tile_size.x - 8, tile_size.y - 22)
	match _exercise:
		&"repair":
			normal = "training/repair-part-tray"
			selected = "training/repair-tool-tray"
			if icon.is_empty():
				caption_box = Rect2(Vector2.ZERO, tile_size)
			else:
				caption_box.size.y = 13
		&"meal":
			var prefix := "training/meal-slot-" if tile_size.x > 55 else "training/seasoning-slot-"
			normal = prefix + "idle"
			selected = prefix + "selected"
			ink = Art.TEXT_LIGHT
		&"ritual":
			normal = "recipe/recipe_normal"
			selected = "recipe/recipe_selected"
			ink = Layout.NIGHT_INK
			icon_box = Rect2(5, 3, 43, tile_size.y - 6)
			caption_box = Rect2(49, 0, tile_size.x - 53, tile_size.y)
		&"alchemy":
			normal = "alchemy/material_normal"
			selected = "alchemy/material_selected"
			ink = Art.INNER_LIGHT
			if not icon.is_empty():
				caption_box.size.y = 12
				caption_box.position.y = tile_size.y - 15
				icon_box = Rect2(7, 4, tile_size.x - 14, tile_size.y - 19)
			else:
				caption_box = Rect2(Vector2.ZERO, tile_size)
	Art.button(button, [normal, selected, selected], 0, Vector4.ZERO)
	_add_texture(button, icon, icon_box)
	var label := _add_caption(button, caption, caption_box, ink, 10 if _exercise != &"ritual" else 13)
	if _exercise == &"ritual":
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _add_texture(parent: Control, key: String, bounds: Rect2) -> void:
	if key.is_empty():
		return
	var image := TextureRect.new()
	image.name = "Artwork"
	image.texture = Art.texture(key)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	image.position = bounds.position
	image.size = bounds.size


func _add_caption(parent: Control, text: String, bounds: Rect2, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	label.position = bounds.position
	label.size = bounds.size
	return label


func _select(field: String, index: int) -> void:
	if _done or _draft.get(field) == index:
		return
	match _exercise:
		&"repair":
			GameAudio.play(&"metal")
		&"alchemy":
			GameAudio.play(&"glass")
		_:
			GameAudio.play(&"click")
	_draft[field] = index
	if field == "spell":
		_draft["ritual_hits"] = 0
		_ritual_running = false
		set_process(false)
		_primary.text = _lesson["action"]
	_instrument.clear_reaction()
	if _exercise == &"alchemy":
		%ResultIcon.hide()
	_publish_draft()
	_refresh_instrument()
	_pulse_choice(field, index)
	if not _ritual_running:
		_set_feedback("")


func _pulse_choice(field: String, index: int) -> void:
	var choice := _choices.find_child("Choice_%s_%d" % [field, index], true, false)
	if choice == null:
		return
	var artwork := choice.get_node_or_null("Artwork") as TextureRect
	if artwork == null:
		return
	if artwork.has_meta(&"selection_tween"):
		var previous := artwork.get_meta(&"selection_tween") as Tween
		previous.kill()
	artwork.pivot_offset = artwork.size * 0.5
	artwork.scale = Vector2.ONE * 0.92
	var motion := artwork.create_tween()
	artwork.set_meta(&"selection_tween", motion)
	motion.tween_property(artwork, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _inspect_fan() -> void:
	if _done:
		return
	var already_inspected: bool = _draft.get("inspected", false)
	_draft["inspected"] = true
	_show_observation()
	_publish_draft()
	_refresh_instrument()
	_set_feedback("")
	if not already_inspected:
		GameAudio.play(&"click")
		_instrument.pulse_repair(false)


func _show_observation() -> void:
	_case_text.text = _lesson["inspect"]
	_case_text.tooltip_text = _case_text.text
	_inspect.text = "查看故障" if _fault_caption.is_empty() else _fault_caption
	_instrument.inspected = true


func _perform() -> void:
	if _done:
		return
	var missing := _missing_requirement()
	if not missing.is_empty():
		_set_feedback("现在还不能这样做。" + missing, true)
		return
	if not _ritual_running and _before_attempt.is_valid() and _before_attempt.call(get_draft()):
		return
	if _exercise == &"ritual":
		if _ritual_running:
			_strike_rune()
		else:
			_start_ritual()
		return
	var problem := Rules.evaluate(_exercise, _draft, _lesson)
	if problem.is_empty():
		_complete()
	else:
		_set_feedback(problem, true)
		if _exercise == &"repair":
			_instrument.pulse_repair(true)
		elif _exercise == &"alchemy":
			var reaction := "result_surge_green" if Rules.spectrum(_draft, _lesson).x > Rules.SPECTRUM_MAX.x else "result_standard_yellow"
			_instrument.show_alchemy_reaction(false)
			_show_stamp("alchemy/" + reaction)


func _missing_requirement() -> String:
	if _exercise == &"repair" and not _draft.get("inspected", false):
		return "请先观察设备的故障症状。"
	for row: Dictionary in _lesson.get("options", []):
		if not _draft.has(row["id"]):
			return "请选择%s。" % row["label"]
	return ""


func _start_ritual() -> void:
	GameAudio.play(&"flip", 1.25)
	_ritual_running = true
	_ritual_failed = false
	_ritual_phase = _next_beat() - Rules.RITUAL_LEAD
	_primary.text = "引导符文"
	_set_feedback("光标进入标亮的弧段时引导魔力。")
	_refresh_instrument()
	set_process(true)


func _strike_rune() -> void:
	if not _in_ritual_window():
		_miss_rune("魔力没有对准符文。")
		return
	GameAudio.play(&"text", 1.0 + _ritual_hits() * 0.12)
	_instrument.pulse_rune(_ritual_hits(), true)
	_draft["ritual_hits"] += 1
	_publish_draft()
	if _ritual_hits() == Rules.RUNES:
		_ritual_running = false
		set_process(false)
		var problem := Rules.evaluate(_exercise, _draft, _lesson)
		if not problem.is_empty():
			_draft["ritual_hits"] = 0
			_publish_draft()
			_primary.text = _lesson["action"]
			_refresh_instrument()
			_set_feedback(problem, true)
			_refresh_instrument()
			return
		_refresh_instrument()
		_complete()
	else:
		_set_feedback("符文已点亮。跟随光标移向下一枚。")
		_refresh_instrument()


func _miss_rune(message: String) -> void:
	_ritual_running = false
	_ritual_failed = true
	set_process(false)
	_primary.text = "重新引导"
	_set_feedback(message + " 可以重试。", true)
	_instrument.pulse_rune(_ritual_hits(), false)
	_refresh_instrument()


func _next_beat() -> float:
	return float(_ritual_hits()) / Rules.RUNES


func _ritual_hits() -> int:
	return _draft.get("ritual_hits", 0)


func _in_ritual_window() -> bool:
	return _ritual_running and absf(_ritual_phase - _next_beat()) <= Rules.RITUAL_WINDOW


func _refresh_instrument(animated := true) -> void:
	match _exercise:
		&"alchemy":
			if _is_drink():
				return
			var ready := _missing_requirement().is_empty()
			_preview_button.disabled = not ready
			_preview_button.icon = Art.texture("alchemy/preview_ready" if ready else "alchemy/preview_disabled")
			var sample := "iron_leaf" if _draft.get("sample", 0) == 1 else "forge_odor"
			%ConsultDrawing.texture = Art.texture("alchemy/consultation/" + sample)
			_instrument.show_spectrum(Rules.spectrum(_draft, _lesson), ready, animated)
		&"meal":
			_instrument.show_meal(_draft.get("dish", -1), _draft.get("seasoning", -1), animated)
			var order_check: TextureRect = %ResultIcon
			order_check.texture = Art.texture("training/meal-done")
			order_check.modulate.a = 0.46
			order_check.visible = _draft.has("dish") and _draft.has("seasoning")
		&"ritual":
			var show_board := _ritual_running or _ritual_failed or _ritual_hits() > 0
			if show_board != _ritual_board_visible:
				_ritual_board_visible = show_board
				Layout.ritual_screen(self, show_board)
				_primary.grab_focus()
			var armed := _in_ritual_window()
			if armed != _ritual_armed:
				_ritual_armed = armed
				if armed and ritual_ready_style:
					for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
						_primary.add_theme_stylebox_override(state, ritual_ready_style)
				else:
					Art.button_family(_primary, "info/inner/button_")
			_instrument.ritual_progress = _ritual_hits()
			_instrument.ritual_phase = _ritual_phase
			_instrument.ritual_running = _ritual_running
			_instrument.ritual_failed = _ritual_failed
			_instrument.ritual_armed = armed
	_instrument.queue_redraw()


func _set_feedback(message: String, warning := false, success := false) -> void:
	var color := Color("#f9e4bc")
	if warning:
		GameAudio.play(&"error")
		_status.text = "请调整"
		color = Color("#ffb59a")
	elif success:
		_status.text = "完成"
		color = Color("#b9e0ad")
	elif message.is_empty():
		var missing := _missing_requirement()
		_status.text = "可操作" if missing.is_empty() else "待准备"
		message = missing
	else:
		_status.text = "操作反馈"
	if _exercise == &"repair":
		color = Color("#692f24") if warning else (Color("#26522e") if success else Art.INK)
	_status.add_theme_color_override(&"font_color", color)
	_feedback.add_theme_color_override(&"font_color", color)
	if message != _feedback.text:
		_feedback.text = message
		if _feedback_tween:
			_feedback_tween.kill()
		_feedback.modulate.a = 0.76
		_feedback_tween = create_tween()
		_feedback_tween.tween_property(_feedback, "modulate:a", 1.0, 0.12)


func _publish_draft() -> void:
	draft_changed.emit(get_draft())


func get_draft() -> Dictionary:
	return _draft.duplicate()


func _leave() -> void:
	if _done:
		return
	set_process(false)
	_ritual_running = false
	_publish_draft()
	exited.emit()


func _complete() -> void:
	_done = true
	_primary.disabled = true
	_exit_button.disabled = true
	_inspect.disabled = true
	if _preview_button != null:
		_preview_button.disabled = true
	for button in _fault_buttons:
		button.disabled = true
	for row in _choices.get_children():
		for tile in row.get_children():
			if tile is Button:
				_lock_choice(tile)
	match _exercise:
		&"meal":
			GameAudio.play(&"restaurant")
		&"alchemy":
			GameAudio.play(&"glass")
		&"repair":
			GameAudio.play(&"repair_complete")
		&"ritual":
			GameAudio.play(&"ritual_complete")
	_set_feedback("操作成功。", false, true)
	var duration: float = COMPLETION_BEATS[_exercise]
	_instrument.play_completion(duration)
	if _exercise in [&"meal", &"repair"]:
		_show_stamp("training/" + String(_exercise) + "-done")
	if _exercise == &"alchemy" and not _is_drink():
		_primary.icon = Art.texture("alchemy/brew_disabled")
		_instrument.show_alchemy_reaction(true)
		_show_stamp("alchemy/result_iridescent_gold")
	_completion_beat = create_tween()
	_completion_beat.tween_interval(duration)
	await _completion_beat.finished
	solved.emit()


func _lock_choice(button: Button) -> void:
	var state := &"pressed" if button.button_pressed else &"normal"
	button.add_theme_stylebox_override(&"disabled", button.get_theme_stylebox(state))
	button.disabled = true


func _show_stamp(key: String) -> void:
	if _stamp_tween != null:
		_stamp_tween.kill()
	var stamp: TextureRect = %ResultIcon
	stamp.texture = Art.texture(key)
	stamp.pivot_offset = stamp.size * 0.5
	stamp.modulate.a = 0.35
	stamp.scale = Vector2.ONE * 0.70
	stamp.show()
	_stamp_tween = create_tween().set_parallel(true)
	_stamp_tween.tween_property(stamp, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stamp_tween.tween_property(stamp, "modulate:a", 1.0, 0.16)


func _valid_index(value: Variant, count: int) -> int:
	if value is int or value is float:
		if value >= 0 and value < count and value == floor(value):
			return int(value)
	return -1
