extends Control

signal solved
signal exited
signal draft_changed(draft: Dictionary)

const Art := preload("res://views/ui/ui_art.gd")
const Rules := preload("res://views/training/training_rules.gd")
const Instrument := preload("res://views/training/training_instrument.gd")
const ICONS := {
	"part": ["repair/part_blade", "repair/part_gear", "repair/part_washer"],
	"tool": ["repair/tool_wrench", "repair/tool_hammer", "repair/tool_screwdriver"],
	"dish": ["meal/stew", "meal/grilled", "meal/cold_salad", "meal/noodle_soup"],
	"seasoning": ["meal/sea_salt", "meal/chili_oil", "meal/aromatic_vinegar", "meal/no_seasoning"],
	"spell": ["spells/calm_wind_unlocked"],
	"base": ["alchemy/materials/mist_bell_unlocked", "alchemy/materials/sleepwort_unlocked", "alchemy/materials/mist_dew_grass_unlocked"],
	"sample": ["alchemy/material_none_icon", "alchemy/materials/blackwater_sample_unlocked", "alchemy/materials/star_berry_unlocked"],
	"catalyst": ["alchemy/materials/bitter_gall_unlocked", "alchemy/materials/mooncap_unlocked", "alchemy/materials/frost_crystal_unlocked"],
}
const LOCKED_SPELLS := [
	["growth", "催长术"], ["sleep", "安眠术"], ["clear_sky", "放晴术"], ["gentle_rain", "甘霖术"],
]
const TRAY_EMBLEMS := {
	"base": "base", "sample": "surface", "catalyst": "modifier",
}
const GUIDE := {
	&"repair": "根据新的症状调整零件与工具，然后再次检修。",
	&"meal": "听听船员怎么说，根据他的反馈调整餐食。",
	&"ritual": "按空格或点击「引导符文」。错过时机可重试，已点亮的符文会保留。",
	&"alchemy": "更换材料时，观察光点向哪里移动。表之质也可以不添加。",
}

@export var ritual_ready_style: StyleBox

@onready var _title: Label = %TrainingTitle
@onready var _case_title: Label = %CaseTitle
@onready var _case_text: Label = %CaseText
@onready var _instrument: Instrument = %Instrument
@onready var _choices: VBoxContainer = %Choices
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


func _ready() -> void:
	set_process(false)
	_primary.pressed.connect(_perform)
	_inspect.pressed.connect(_inspect_fan)
	_exit_button.pressed.connect(_leave)


func setup(exercise: StringName, draft: Dictionary) -> void:
	_exercise = exercise
	_lesson = Rules.LESSONS.get(exercise, {})
	_draft = {}
	_done = false
	_ritual_running = false
	_ritual_failed = false
	set_process(false)
	_primary.disabled = _lesson.is_empty()
	_primary.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS if exercise == &"ritual" else BaseButton.ACTION_MODE_BUTTON_RELEASE
	_exit_button.disabled = false
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	if _lesson.is_empty():
		_set_feedback("现在还不能这样做。", true)
		return

	_skin_training()
	_title.text = _lesson["title"]
	_case_title.text = _lesson["case"]
	_primary.text = _lesson["action"]
	_guide.text = GUIDE[exercise]
	_inspect.visible = exercise == &"repair"
	_inspect.text = "观察风机"
	_case_text.text = _lesson["brief"]
	_instrument.exercise = exercise
	_instrument.inspected = false
	if exercise == &"repair" and draft.get("inspected") == true:
		_draft["inspected"] = true
		_show_observation()
	if exercise == &"ritual":
		var progress := _valid_index(draft.get("ritual_hits"), Rules.RUNES)
		_draft["ritual_hits"] = maxi(0, progress)
	if exercise == &"alchemy":
		_draft["sample"] = 0
		_add_alchemy_preview()
	for row: Dictionary in _lesson["options"]:
		var field: String = row["id"]
		var selected := _valid_index(draft.get(field), row["choices"].size())
		if selected >= 0:
			_draft[field] = selected
		_build_choice_row(row, _draft.get(field, -1))
	if exercise == &"ritual":
		_add_locked_spells()
	_refresh_instrument(false)
	_set_feedback("")
	if _inspect.visible and not _draft.has("inspected"):
		_inspect.grab_focus()
	else:
		var first_choice := _choices.find_child("Choice_*_0", true, false) as Button
		first_choice.grab_focus()

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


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
	var frame: PanelContainer = $Frame
	var note: PanelContainer = $Frame/Body/Panels/Case
	var bench: PanelContainer = $Frame/Body/Panels/Bench
	var is_repair := _exercise == &"repair"
	var is_inner := _exercise in [&"alchemy", &"ritual"]
	var text_colour := Art.INNER_LIGHT if is_inner else Art.TEXT_LIGHT
	if is_repair:
		Art.panel(frame, "training/repair-panel", 12, Vector4(20, 24, 20, 17))
		Art.panel(note, "training/repair-diagram-paper", 12, Vector4(32, 10, 12, 8))
		Art.panel(bench, "training/repair-note", 9, Vector4(10, 8, 10, 8))
		Art.button_family(_inspect, "info/surface/button_")
		Art.button_text(_inspect, Art.INK)
		var bookmark := AtlasTexture.new()
		bookmark.atlas = Art.texture("training/repair-bookmark")
		bookmark.region = Rect2(0, 60, 43, 56)
		_inspect.icon = bookmark
		_inspect.expand_icon = true
		_inspect.add_theme_constant_override(&"icon_max_width", 14)
		_title.add_theme_color_override(&"font_outline_color", Color("#fff1c6"))
		_title.add_theme_constant_override(&"outline_size", 2)
		text_colour = Art.INK
	elif _exercise == &"meal":
		Art.panel(frame, "training/meal-panel", 12, Vector4(20, 16, 20, 17))
		Art.panel(note, "training/meal-message", 9, Vector4(27, 10, 12, 8))
	elif _exercise == &"alchemy":
		Art.panel(frame, "alchemy/workshop_panel", 12, Vector4(20, 16, 20, 17))
		Art.panel(note, "alchemy/consultation_panel", 9, Vector4(12, 8, 12, 8))
		for label in [_case_title, _case_text]:
			label.add_theme_color_override(&"font_color", Art.INNER_LIGHT)
		Art.panel(bench, "alchemy/material_tray", 6, Vector4(11, 7, 11, 8))
	elif _exercise == &"ritual":
		Art.panel(frame, "alchemy/workshop_panel", 12, Vector4(20, 16, 20, 17))
		Art.panel(note, "rhythm/qte_panel", 10, Vector4(15, 13, 13, 10))
		for label in [_case_title, _case_text]:
			label.add_theme_color_override(&"font_color", Art.INNER_LIGHT)
	for label in [_title, _guide]:
		label.add_theme_color_override(&"font_color", text_colour)
	var info := "info/" + Art.world_folder(is_inner) + "/"
	Art.button_family(_exit_button, info + "button_")
	Art.button_text(_exit_button, Art.INNER_LIGHT if is_inner else Color("#231b17"))
	_skin_primary()


func _skin_primary() -> void:
	var margins := Vector4(10, 4, 10, 4)
	match _exercise:
		&"alchemy":
			_skin_alchemy_button(_primary, "brew", "normal", 54)
			_primary.custom_minimum_size.x = 120.0
			_primary.custom_minimum_size.y = 37.0
		&"meal":
			Art.button(_primary, ["training/meal-serve-idle", "training/meal-serve-hover", "training/meal-serve-pressed"], 0, margins)
			_primary.custom_minimum_size.x = 75.0
			_primary.custom_minimum_size.y = 52.0
			Art.button_text(_primary, Art.INK)
		&"repair":
			Art.button(_primary, ["training/action-normal", "training/action-hover", "training/action-pressed"], 7, margins, Rect2(0, 0, 137, 37))
			Art.button_text(_primary, Art.TEXT_LIGHT)
		&"ritual":
			Art.button_family(_primary, "info/inner/button_")
			Art.button_text(_primary, Art.INNER_LIGHT)


func _add_locked_spells() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 5)
	for spell in LOCKED_SPELLS:
		var tile := TextureRect.new()
		tile.texture = Art.texture("spells/" + spell[0] + "_locked")
		tile.tooltip_text = spell[1] + "（未解锁）"
		tile.texture_filter = Control.TEXTURE_FILTER_NEAREST
		row.add_child(tile)
	_choices.add_child(row)


func _add_alchemy_preview() -> void:
	_preview_button = Button.new()
	_preview_button.text = "光谱"
	_preview_button.tooltip_text = "预览光谱"
	_preview_button.custom_minimum_size = Vector2(55, 30)
	_preview_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skin_alchemy_button(_preview_button, "preview", "ready", 25)
	_preview_button.pressed.connect(func() -> void:
		_instrument.pulse_spectrum()
		_set_feedback("光点已更新，落在标记范围内即可炼成。")
	)
	_primary.get_parent().add_child(_preview_button)
	_primary.get_parent().move_child(_preview_button, _primary.get_index())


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
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 3)
	var field: String = row["id"]
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override(&"separation", 5)
	if field in TRAY_EMBLEMS:
		var emblem := TextureRect.new()
		emblem.texture = Art.texture("alchemy/titles/" + TRAY_EMBLEMS[field] + "_emblem")
		emblem.custom_minimum_size = Vector2(14, 14)
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var plate := PanelContainer.new()
		plate.custom_minimum_size = Vector2(17, 17)
		Art.panel(plate, "alchemy/tray_label_plate", 3, Vector4(1, 1, 1, 1))
		plate.add_child(emblem)
		heading.add_child(plate)
	var label := Label.new()
	label.text = row["label"]
	label.add_theme_font_size_override(&"font_size", 11)
	if _exercise == &"repair":
		label.add_theme_color_override(&"font_color", Art.INK)
		var plate := TextureRect.new()
		var plate_key := "repair-part-title" if field == "part" else "repair-note-title"
		plate.texture = Art.texture("training/" + plate_key)
		plate.custom_minimum_size = Vector2(30, 10)
		plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heading.add_child(plate)
	heading.add_child(label)
	column.add_child(heading)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 4)
	var group := ButtonGroup.new()
	for index in row["choices"].size():
		var button := Button.new()
		button.name = "Choice_%s_%d" % [field, index]
		button.text = row["choices"][index]
		button.custom_minimum_size.y = 33.0
		button.icon = Art.texture(ICONS[field][index])
		button.expand_icon = true
		button.add_theme_constant_override(&"icon_max_width", 23)
		button.add_theme_font_size_override(&"font_size", 11)
		button.tooltip_text = button.text
		_skin_choice(button, field)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = group
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.set_pressed_no_signal(index == selected)
		button.pressed.connect(_select.bind(field, index))
		buttons.add_child(button)
	column.add_child(buttons)
	_choices.add_child(column)


func _skin_choice(button: Button, field: String) -> void:
	var margins := Vector4(6, 3, 6, 3)
	match _exercise:
		&"repair":
			var art := "training/repair-part-tray" if field == "part" else "training/repair-tool-tray"
			Art.button(button, [art], 5, margins)
			var button_region := Rect2(0, 0, 137, 37)
			var hover := Art.frame("training/action-hover", 5, margins, button_region)
			var pressed := Art.frame("training/action-pressed", 5, margins, button_region)
			button.add_theme_stylebox_override(&"hover", hover)
			button.add_theme_stylebox_override(&"pressed", pressed)
			button.add_theme_stylebox_override(&"hover_pressed", pressed)
			Art.button_text(button, Art.INK)
			button.add_theme_color_override(&"font_pressed_color", Art.TEXT_LIGHT)
			button.add_theme_color_override(&"font_hover_color", Art.TEXT_LIGHT)
			button.add_theme_color_override(&"font_hover_pressed_color", Art.TEXT_LIGHT)
		&"meal":
			var art := "training/meal-slot-" if field == "dish" else "training/seasoning-slot-"
			Art.button(button, [art + "idle"], 5, margins)
			var region := Rect2(24, 9, 77, 78) if field == "dish" else Rect2(0, 103, 53, 53)
			var unselected := Art.frame(art + "selected", 5, margins, region)
			button.add_theme_stylebox_override(&"normal", unselected)
			button.add_theme_stylebox_override(&"hover", unselected)
			button.add_theme_stylebox_override(&"disabled", unselected)
			Art.button_text(button, Art.TEXT_LIGHT)
		&"alchemy":
			Art.button(button, ["alchemy/material_normal", "alchemy/material_normal", "alchemy/material_selected", "alchemy/material_uncollected"], 4, margins)
			Art.button_text(button, Art.INNER_LIGHT)
			button.add_theme_color_override(&"font_pressed_color", Art.INK)
			button.add_theme_color_override(&"font_hover_pressed_color", Art.INK)
		&"ritual":
			Art.button_family(button, "info/inner/button_", 4, margins)
			Art.button_text(button, Art.INNER_LIGHT)


func _select(field: String, index: int) -> void:
	if _draft.get(field) == index:
		return
	_draft[field] = index
	_instrument.clear_result()
	_publish_draft()
	_refresh_instrument()
	if not _ritual_running:
		_set_feedback("")


func _inspect_fan() -> void:
	var already_inspected: bool = _draft.get("inspected", false)
	_draft["inspected"] = true
	_show_observation()
	_publish_draft()
	_refresh_instrument()
	_set_feedback("")
	if not already_inspected:
		_instrument.pulse_fan(false)


func _show_observation() -> void:
	_case_text.text = _lesson["inspect"]
	_inspect.text = "查看故障"
	_instrument.inspected = true


func _perform() -> void:
	if _done:
		return
	var missing := _missing_requirement()
	if not missing.is_empty():
		_set_feedback("现在还不能这样做。" + missing, true)
		return
	if _exercise == &"ritual":
		if _ritual_running:
			_strike_rune()
		else:
			_start_ritual()
		return
	var problem := Rules.evaluate(_exercise, _draft)
	if problem.is_empty():
		_complete()
	else:
		_set_feedback(problem, true)
		if _exercise == &"repair":
			_instrument.pulse_fan(true)
		elif _exercise == &"alchemy":
			var reaction := "result_surge_green" if Rules.spectrum(_draft).x > Rules.SPECTRUM_MAX.x else "result_standard_yellow"
			_instrument.show_result(reaction)


func _missing_requirement() -> String:
	if _exercise == &"repair" and not _draft.get("inspected", false):
		return "请先观察设备的故障症状。"
	for row: Dictionary in _lesson.get("options", []):
		if not _draft.has(row["id"]):
			return "请选择%s。" % row["label"]
	return ""


func _start_ritual() -> void:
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
	_instrument.pulse_rune(_ritual_hits(), true)
	_draft["ritual_hits"] += 1
	_publish_draft()
	if _ritual_hits() == Rules.RUNES:
		_ritual_running = false
		set_process(false)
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
			var ready := _missing_requirement().is_empty()
			_preview_button.disabled = not ready
			_preview_button.icon = Art.texture("alchemy/preview_ready" if ready else "alchemy/preview_disabled")
			_instrument.alchemy_sample = _draft.get("sample", 0)
			_instrument.show_spectrum(Rules.spectrum(_draft), ready, animated)
		&"meal":
			_instrument.show_meal(_draft.get("dish", -1), _draft.get("seasoning", -1))
		&"ritual":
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
	draft_changed.emit(_draft.duplicate())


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
	_set_feedback("操作成功。", false, true)
	if _exercise == &"alchemy":
		_primary.icon = Art.texture("alchemy/brew_disabled")
		_instrument.show_result("result_iridescent_gold")
		await get_tree().create_timer(0.7, false).timeout
	solved.emit()


func _valid_index(value: Variant, count: int) -> int:
	if value is int or value is float:
		if value >= 0 and value < count and value == floor(value):
			return int(value)
	return -1
