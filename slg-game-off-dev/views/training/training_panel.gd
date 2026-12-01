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
	"新扇叶": "repair/part_blade",
	"齿轮": "repair/part_gear",
	"传动齿轮": "repair/part_gear",
	"垫圈": "repair/part_washer",
	"密封垫圈": "repair/part_washer",
	"轴承": "repair/part_bearing",
	"支架转轴": "repair/part_hinge",
	"固定卡扣": "repair/part_latch",
	"固定螺栓": "repair/part_bolt",
	"传动链条": "repair/part_chain",
	"开口扳手": "repair/tool_wrench",
	"扳手": "repair/tool_wrench",
	"起子": "repair/tool_screwdriver",
	"螺丝刀": "repair/tool_screwdriver",
	"木槌": "repair/tool_hammer",
	"锤子": "repair/tool_hammer",
	"钳子": "repair/tool_pliers",
}
const ALCHEMY_CHOICE_ART := {
	"火绒花": "alchemy/materials/fire_moss",
	"月露草": "alchemy/materials/moon_dew",
	"暖根粉": "alchemy/materials/warmroot",
	"银叶露": "alchemy/materials/silver_dew",
	"红茶": "alchemy/materials/black_tea",
	"雾铃花茶": "alchemy/materials/mist_bell_unlocked",
	"月露草茶": "alchemy/materials/moon_dew",
	"麦芽": "alchemy/materials/barley",
	"蜜酿": "alchemy/materials/honey_wine",
	"星莓": "alchemy/materials/star_berry_unlocked",
	"清泉水": "alchemy/materials/spring_water",
	"蜂蜜": "alchemy/materials/honey_jar",
	"不加香料": "alchemy/material_none_icon",
}
const GUIDE := {
	&"repair": "根据新的症状调整零件与工具，然后再次检修。",
	&"meal": "听听船员怎么说，根据他的反馈调整餐食。",
	&"ritual": "光标进入亮弧时，\n按空格或点击下方按钮。\n重试保留已点亮的符文。",
	&"alchemy": "更换材料，让光点落入合格区。",
}
const COMPLETION_BEATS := {&"repair": 0.48, &"meal": 0.55, &"ritual": 0.56, &"alchemy": 0.70}
const FIRST_HINT_DELAY := 10.0
const HINT_ERROR_LIMIT := 3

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
@onready var _change_recipe: Button = %ChangeRecipe

var _exercise: StringName
var _lesson: Dictionary
var _draft: Dictionary
var _ritual_phase := 0.0
var _ritual_running := false
var _ritual_failed := false
var _ritual_armed := false
var _ritual_slots: Array[int] = []
var _done := false
var _feedback_tween: Tween
var _preview_button: Button
var _before_attempt: Callable
var _ritual_board_visible := false
var _browsing_ritual_recipes := false
var _fault_buttons: Array[Button] = []
var _current_fault := 0
var _stamp_tween: Tween
var _completion_beat: Tween
var _hint_time := FIRST_HINT_DELAY
var _hint_errors := 0
var _hint_overlay: Panel
var _hint_active := false


func _ready() -> void:
	get_tree().call_group(&"game_hud", &"close_work_record")
	set_process(false)
	_primary.pressed.connect(_perform)
	_inspect.pressed.connect(_activate_fault_slot.bind(0))
	_exit_button.pressed.connect(_leave)
	_change_recipe.pressed.connect(_browse_ritual_recipes)


func setup(exercise: StringName, draft: Dictionary, config: Dictionary = {}, animate_open := true) -> void:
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
	_ritual_armed = false
	_ritual_board_visible = false
	_browsing_ritual_recipes = false
	_clear_hint()
	if animate_open:
		_hint_time = FIRST_HINT_DELAY
		_hint_errors = 0
		_hint_active = false
	set_process(false)
	if is_instance_valid(_preview_button):
		_preview_button.get_parent().remove_child(_preview_button)
		_preview_button.queue_free()
		_preview_button = null
	_primary.icon = null
	_primary.remove_theme_color_override(&"font_outline_color")
	_primary.remove_theme_constant_override(&"outline_size")
	_case_text.add_theme_font_size_override(&"font_size", 12)
	_case_text.remove_theme_constant_override(&"line_spacing")
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_guide.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_primary.disabled = _lesson.is_empty()
	_primary.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS if exercise == &"ritual" else BaseButton.ACTION_MODE_BUTTON_RELEASE
	_exit_button.disabled = false
	var on_draft: Callable = config.get("on_draft", Callable())
	_exit_button.text = "暂离" if on_draft.is_valid() else "离开"
	_exit_button.tooltip_text = "暂离操作并保留当前选择" if on_draft.is_valid() else "结束本次操作"
	_change_recipe.hide()
	_inspect.disabled = false
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	if _lesson.is_empty():
		_set_feedback("现在还不能这样做。", true)
		return

	_instrument.reset_visuals()
	_instrument.exercise = exercise
	_instrument.repair_device = _repair_device()
	_instrument.inspected = false
	_feedback.text = ""
	_case_text.text = _lesson["brief"]
	var extended_note := exercise == &"alchemy" and tr(_case_text.text).length() > 48
	_skin_training()
	Layout.fit_copy(_title, _lesson["title"], 15, 10)
	Layout.fit_copy(_case_title, _lesson["case"], 12, 9)
	if exercise == &"ritual":
		Layout.fit_copy(_title, "法术配方", 15)
		_set_ritual_context()
	elif exercise == &"repair":
		Layout.fit_copy(_title, tr("维修工单 · ") + tr(_lesson["title"]), 15, 10)
		Layout.fit_copy(_case_title, "当前故障", 12)
	elif exercise == &"alchemy":
		var has_sample: bool = _lesson["options"].any(func(row: Dictionary) -> bool: return row["id"] == "sample")
		var drawing := _consultation_art()
		Layout.alchemy_context(self, extended_note or drawing.is_empty(), _is_drink(), has_sample)
		if not drawing.is_empty():
			%ConsultDrawing.texture = Art.texture("alchemy/consultation/" + drawing)
		var ordered: Array = _lesson["options"].duplicate()
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return Layout.ALCHEMY_TRAYS[a["id"]] < Layout.ALCHEMY_TRAYS[b["id"]]
		)
		_lesson["options"] = ordered
		_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		Layout.fit_copy(_case_title, _lesson["case"], 12, 9)
	_set_case_copy(_lesson["brief"])
	_primary.text = _lesson["action"]
	var default_guide := "选好基底和辅料，再开始调制。" if _is_drink() else GUIDE[exercise] as String
	Layout.fit_copy(_guide, _lesson.get("guide", default_guide), 11)
	_inspect.visible = exercise == &"repair"
	_inspect.text = "观察设备"
	_inspect.tooltip_text = _inspect.text
	_setup_fault_cards()
	if exercise == &"repair" and draft.get("inspected") == true:
		_draft["inspected"] = true
		_show_observation()
	if exercise == &"ritual":
		var progress := _valid_index(draft.get("ritual_hits"), Rules.RUNES)
		_draft["ritual_hits"] = maxi(0, progress)
		var mask := _valid_index(draft.get("ritual_mask"), 1 << Rules.RITUAL_SLOTS)
		if mask < 0 or Rules.ritual_slots(mask).size() != Rules.RUNES:
			mask = Rules.LEGACY_RITUAL_MASK if progress > 0 else Rules.random_ritual_mask()
		_set_ritual_mask(mask)
	if exercise == &"alchemy" and not _is_drink():
		_add_alchemy_preview()
	for row: Dictionary in _lesson["options"]:
		var field: String = row["id"]
		var selected := _valid_index(draft.get(field, 0 if field == "sample" else -1), row["choices"].size())
		if selected >= 0:
			_draft[field] = selected
		_build_choice_row(row, _draft.get(field, -1))
	if exercise == &"ritual":
		if _draft.has("spell"):
			_primary.text = _ritual_start_text()
		else:
			_draft["ritual_hits"] = 0
		_refresh_spell_description()
	Layout.fit_button(_primary, 13)
	Layout.fit_button(_exit_button, 11)
	Layout.fit_button(_change_recipe, 11)
	_refresh_instrument(false)
	_set_feedback("")
	_refresh_operation_hint()
	set_process(true)
	var inspection := _inspection_button()
	if inspection.visible and (not _draft.has("inspected") or not animate_open):
		inspection.grab_focus()
	elif _ritual_board_visible:
		_primary.grab_focus()
	else:
		var first_choice := _choices.find_child("Choice_*_0", true, false) as Button
		if first_choice != null:
			first_choice.grab_focus()
		else:
			_primary.grab_focus()

	if animate_open:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _is_drink() -> bool:
	return _exercise == &"alchemy" and _lesson.get("drink", false)


func _consultation_art() -> String:
	return "iron_leaf" if _lesson["case"] in ["样本与光谱", "问诊记录"] else ""


func handle_input(event: InputEvent) -> bool:
	if event.is_action(&"ui_cancel"):
		if not _done and event.is_action_pressed(&"ui_cancel"):
			_leave()
		return true
	if event.is_action(&"shift_world"):
		if not _done and event.is_action_pressed(&"shift_world"):
			_set_feedback("请先离开当前操作，再切换世界。", true)
		return true
	if event.is_action(&"gameplay_operate"):
		if not _done and event.is_action_pressed(&"gameplay_operate"):
			if _inspect.visible and not _draft.get("inspected", false):
				_inspect_fan()
			else:
				_perform()
		return true
	if _done:
		return event.is_action(&"ui_accept")
	if event.is_echo() and event.is_action(&"ui_accept"):
		return true
	var focused := get_viewport().gui_get_focus_owner()
	if _ritual_running and event.is_action(&"ui_accept") and (focused == null or focused == _primary):
		if event.is_action_pressed(&"ui_accept"):
			_strike_rune()
		return true
	return false


func _process(delta: float) -> void:
	if _ritual_running:
		_ritual_phase += delta / Rules.RITUAL_PERIOD
		if _ritual_phase > _next_beat() + Rules.RITUAL_WINDOW:
			_miss_rune("光标已经掠过符文。")
		_refresh_instrument()
		return
	if not _hint_active:
		_hint_time -= delta
		if _hint_time <= 0.0:
			_show_operation_hint()


func _show_operation_hint() -> void:
	_hint_errors = 0
	_hint_active = true
	_refresh_operation_hint()


func _register_mistake(message: String) -> void:
	_set_feedback(message, true)
	if _hint_active:
		_refresh_operation_hint()
		return
	_hint_errors += 1
	if _hint_errors >= HINT_ERROR_LIMIT:
		_show_operation_hint()


func _hint_target() -> Button:
	var inspection := _inspection_button()
	if inspection.visible and not _draft.get("inspected", false):
		return inspection
	if _choices.visible:
		var answer := Rules.suggested_draft(_exercise, _draft, _lesson)
		for row: Dictionary in _lesson["options"]:
			var field: String = row["id"]
			var choice: int = answer.get(field, _draft.get(field, 0))
			if choice != _draft.get(field, -1):
				return _choices.find_child("Choice_%s_%d" % [field, choice], true, false) as Button
	return _primary


func _refresh_operation_hint() -> void:
	if not _hint_active or _ritual_running:
		return
	var button := _hint_target()
	if is_instance_valid(_hint_overlay) and _hint_overlay.get_parent() == button:
		return
	_clear_hint()
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		return
	var outline := StyleBoxFlat.new()
	outline.bg_color = Color("#f7dd891e")
	outline.border_color = Color("#ffe6a2")
	outline.set_border_width_all(2)
	outline.set_corner_radius_all(3)
	var overlay := Panel.new()
	overlay.name = "OperationHint"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.modulate.a = 0.28
	overlay.add_theme_stylebox_override(&"panel", outline)
	button.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint_overlay = overlay
	var flash := overlay.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	flash.tween_property(overlay, "modulate:a", 1.0, 0.50)
	flash.tween_property(overlay, "modulate:a", 0.28, 0.50)


func _clear_hint() -> void:
	if is_instance_valid(_hint_overlay):
		_hint_overlay.hide()
		_hint_overlay.queue_free()
	_hint_overlay = null


func _skin_training() -> void:
	Layout.paint(self, _exercise)
	var inner := _exercise in [&"ritual", &"alchemy"]
	for button in [_primary, _inspect, _change_recipe]:
		Art.button_focus(button, inner)
	_choices.show()
	match _exercise:
		&"repair":
			_skin_fault_button(_inspect, _repair_fault_art(_lesson["title"]))
			Art.button(_primary, ["training/repair-action-normal", "training/repair-action-hover", "training/repair-action-pressed"], 0, Vector4.ZERO)
			Art.button_text(_primary, Art.TEXT_LIGHT)
		&"meal":
			var art := "training/meal-serve-"
			Art.button(_primary, [art + "idle", art + "hover", art + "pressed", art + "disabled"], 0, Vector4(27, 0, 0, 12))
			Art.button_text(_primary, Layout.DAY_INK)
		&"alchemy":
			var skins := ["alchemy/brew_normal", "alchemy/brew_normal", "alchemy/brew_pressed", "alchemy/brew_disabled"]
			Art.button(_primary, skins, 0, Vector4.ZERO)
			Art.apply_badge_feedback(_primary, skins[0], true)
			_primary.add_theme_stylebox_override(&"disabled", Art.frame(skins[3], 0, Vector4.ZERO))
			Art.button_text(_primary, Art.INNER_LIGHT, Color("#c4b9da"))
			_primary.add_theme_color_override(&"font_outline_color", Color("#2b234a"))
			_primary.add_theme_constant_override(&"outline_size", 4)
		&"ritual":
			Art.button_family(_primary, "info/inner/button_")
			Art.button_text(_primary, Art.INNER_LIGHT)
			Art.button_family(_change_recipe, "info/inner/button_")
			Art.button_text(_change_recipe, Art.INNER_LIGHT)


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


func _repair_fault_art(title: String) -> String:
	if "转轴" in title:
		return "part_hinge"
	if "固定扣" in title:
		return "part_latch"
	var art := {&"fan": "fault_blade_dent", &"valve": "fault_pipe_leak", &"cargo": "part_chain"}
	return art.get(_instrument.repair_device, "part_gear")


func _setup_fault_cards() -> void:
	_current_fault = 0
	var cards: Array = _lesson.get("fault_cards", []) if _exercise == &"repair" else []
	for index in _fault_buttons.size():
		_fault_buttons[index].visible = index + 1 < cards.size()
	if cards.is_empty():
		return
	_feedback.position.y = 229
	_feedback.size.y = 57
	# Keep each card mounted in its original slot while switching faults.
	while _fault_buttons.size() + 1 < cards.size():
		var button := Button.new()
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_inspect.get_parent().add_child(button)
		_fault_buttons.append(button)
		button.pressed.connect(_activate_fault_slot.bind(_fault_buttons.size()))
	for index in cards.size():
		var card: Dictionary = cards[index]
		var label: String = card["title"]
		var button := _inspect if index == 0 else _fault_buttons[index - 1]
		button.position = _inspect.position + Vector2(0, 65 * index)
		button.size = _inspect.size
		button.show()
		button.text = tr(label) + (tr(" · 已修") if card["solved"] else "")
		button.tooltip_text = button.text if card["solved"] else tr("观察%s") % tr(label)
		button.disabled = card["solved"]
		_skin_fault_button(button, _repair_fault_art(label), card["current"])
		if card["current"]:
			_current_fault = index


func _inspection_button() -> Button:
	return _inspect if _current_fault == 0 else _fault_buttons[_current_fault - 1]


func _activate_fault_slot(index: int) -> void:
	if _done:
		return
	if index == _current_fault:
		_inspect_fan()
		return
	var card: Dictionary = _lesson["fault_cards"][index]
	if not card["solved"]:
		_activate_and_inspect_fault.call_deferred(card["activate"])


func _activate_and_inspect_fault(activate: Callable) -> void:
	if not _done and not is_queued_for_deletion() and activate.call():
		_inspect_fan()


func _skin_fault_button(button: Button, icon_key: String, selected := false) -> void:
	var art := "training/repair-fault-"
	var idle := art + ("selected" if selected else "idle")
	Art.button(button, [idle, art + "selected", art + "selected", idle], 0, Vector4(9, 0, 4, 0))
	Art.button_text(button, Layout.DAY_INK)
	Art.button_focus(button, false)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = Art.texture("repair/" + icon_key)
	button.expand_icon = true
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_constant_override(&"icon_max_width", 42)
	button.add_theme_font_size_override(&"font_size", 10)


func _add_alchemy_preview() -> void:
	_preview_button = Button.new()
	_preview_button.name = "SpectrumPreview"
	_preview_button.tooltip_text = "横轴是活性，纵轴是调和度。框出的范围是合格区。"
	_preview_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_preview_button.accessibility_name = tr("查看光谱")
	if Layout.is_english():
		_preview_button.text = "光谱"
		_preview_button.add_theme_font_size_override(&"font_size", 9)
		Art.button_family(_preview_button, "info/inner/button_", 4, Vector4(3, 0, 3, 0))
		Art.button_text(_preview_button, Art.INNER_LIGHT)
	else:
		var skin := "alchemy/spectrum_button_"
		Art.button(_preview_button, [skin + "normal", skin + "hover", skin + "pressed"], 0, Vector4.ZERO)
		var disabled := Art.frame(skin + "normal", 0, Vector4.ZERO).duplicate() as StyleBoxTexture
		disabled.modulate_color = Color("#b5acc9")
		_preview_button.add_theme_stylebox_override(&"disabled", disabled)
	Art.button_focus(_preview_button, true)
	_preview_button.pressed.connect(_preview_spectrum)
	_primary.get_parent().add_child(_preview_button)
	var bounds := Layout.alchemy_rect(Layout.ALCHEMY_PREVIEW)
	_preview_button.position = bounds.position
	_preview_button.size = bounds.size


func _preview_spectrum() -> void:
	var offset := Rules.spectrum_offset(Rules.spectrum(_draft, _lesson))
	var directions: PackedStringArray = []
	if offset.x != 0:
		directions.append(tr("活性偏低") if offset.x < 0 else tr("活性偏高"))
	if offset.y != 0:
		directions.append(tr("调和度偏低") if offset.y < 0 else tr("调和度偏高"))
	if not directions.is_empty():
		_set_feedback(tr("%s。\n换一种材料后再检查光谱。") % tr("、").join(directions), true)
	elif Rules.evaluate(_exercise, _draft, _lesson).is_empty():
		_set_feedback("光谱已达标，可以炼成。")
	else:
		_set_feedback("光谱已达标。\n再核对问诊记录中的材料要求。", true)


func _build_choice_row(row: Dictionary, selected: int) -> void:
	var english := Layout.is_english()
	var field: String = row["id"]
	var bounds := Layout.choice_space(_exercise, field)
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
			_add_texture(row_control, title_key, Rect2(0, 0, 75, 26))
			_add_caption(row_control, _tile_caption(row["label"]), Rect2(25, 4, 43, 18), Art.TEXT_LIGHT, 10)
			tile_size = Vector2(47 if english else 45, 61)
			stride = Vector2(48, 0)
			space.y = 28
		&"meal":
			tile_size = Vector2(77, 78) if field == "dish" else Vector2(54, 53)
			stride = Vector2(85, 0) if field == "dish" else Vector2(63, 0)
		&"ritual":
			tile_size = Vector2(206, 48 if count <= 5 else 40)
			stride = Vector2(0, 53 if count <= 5 else 44)
		&"alchemy":
			var tray_art: String = TRAY_EMBLEMS[field]
			_add_texture(row_control, "alchemy/material_tray", Rect2(Vector2.ZERO, bounds.size))
			if english:
				_add_caption(row_control, row["label"], Rect2(0, -16, 136, 14), Art.INNER_LIGHT, 9).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			else:
				_add_texture(row_control, "alchemy/nameplate_" + tray_art, Rect2(0, -18, 72, 15))
			_add_texture(row_control, "alchemy/tray_label_plate", Rect2(3, 1, 46, 46))
			_add_texture(row_control, "alchemy/titles/" + tray_art + "_emblem", Rect2(11, 8, 30, 30))
			tile_size = Vector2(46, 43) if english else Vector2(40, 40)
			stride = Vector2(52, 0)
			space = Vector2(62, 4)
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
		elif _exercise == &"alchemy":
			icon = ALCHEMY_CHOICE_ART.get(button.tooltip_text, icon)
			if icon.is_empty():
				icon = "alchemy/material_unknown_icon"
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
	var english := Layout.is_english()
	var normal := ""
	var selected := ""
	var ink := Layout.DAY_INK
	var caption := button.tooltip_text
	button.accessibility_name = tr(caption)
	var caption_box := Rect2(0, tile_size.y - 17, tile_size.x, 15)
	var icon_box := Rect2(4, 4, tile_size.x - 8, tile_size.y - 22)
	match _exercise:
		&"repair":
			normal = "training/repair-part-tray"
			selected = "training/repair-tool-tray"
			if icon.is_empty():
				caption_box = Rect2(Vector2.ZERO, tile_size)
			elif english:
				caption_box = Rect2(2, 33, tile_size.x - 4, 27)
				icon_box.size.y = 29
			else:
				caption_box.size.y = 13
		&"meal":
			var prefix := "training/meal-slot-" if tile_size.x > 55 else "training/seasoning-slot-"
			normal = prefix + "idle"
			selected = prefix + "selected"
			ink = Art.TEXT_LIGHT
			if english:
				caption_box = Rect2(3, tile_size.y - 22, tile_size.x - 6, 19)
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
			if icon.is_empty():
				caption_box = Rect2(Vector2.ZERO, tile_size)
			elif english:
				caption_box = Rect2(2, 18, 42, 24)
				icon_box = Rect2(12, 2, 22, 16)
			else:
				caption_box = Rect2(0, 25, 40, 12)
				icon_box = Rect2(7, 3, 26, 23)
	var subtle_hover := _exercise in [&"alchemy", &"ritual"]
	var hover := normal if subtle_hover else selected
	Art.button(button, [normal, hover, selected], 0, Vector4.ZERO)
	if subtle_hover:
		Art.apply_badge_feedback(button, normal, true)
	else:
		Art.button_focus(button, false)
	_add_texture(button, icon, icon_box)
	var font_size := 10
	if _exercise == &"ritual":
		font_size = 13
	elif _exercise == &"alchemy":
		font_size = 9
	var tile_copy := caption if _exercise == &"ritual" else _tile_caption(caption)
	var label := _add_caption(button, tile_copy, caption_box, ink, font_size, english and _exercise != &"ritual")
	if _exercise == &"ritual":
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = Rules.SPELL_DESCRIPTIONS.get(caption, "")
	elif _exercise == &"alchemy":
		label.add_theme_color_override(&"font_outline_color", Color("#201a36"))
		label.add_theme_constant_override(&"outline_size", 2)


func _tile_caption(text: String) -> String:
	var compact := tr(text, &"training tile")
	return tr(text) if compact == text else compact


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


func _add_caption(parent: Control, text: String, bounds: Rect2, color: Color, font_size: int, wrap := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	label.position = bounds.position
	label.size = bounds.size
	Layout.fit_copy(label, text, font_size)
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
		_ritual_failed = false
		_set_ritual_mask(Rules.random_ritual_mask())
		_primary.text = _ritual_start_text()
		_refresh_spell_description()
	_publish_draft()
	_refresh_instrument()
	_refresh_operation_hint()
	if _exercise != &"alchemy":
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
	_refresh_operation_hint()
	_set_feedback("")
	if not already_inspected:
		GameAudio.play(&"click")
		_instrument.pulse_repair(false)


func _show_observation() -> void:
	_set_case_copy(_lesson["inspect"])
	if _lesson.get("fault_cards", []).is_empty():
		_inspect.text = "查看故障"
	_instrument.inspected = true


func _perform() -> void:
	if _done:
		return
	var missing := _missing_requirement()
	if not missing.is_empty():
		_register_mistake(missing)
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
		_register_mistake(problem)
		if _exercise == &"repair":
			_instrument.pulse_repair(true)


func _missing_requirement() -> String:
	if _exercise == &"repair" and not _draft.get("inspected", false):
		return "请先观察设备的故障症状。"
	for row: Dictionary in _lesson.get("options", []):
		if not _draft.has(row["id"]):
			return tr("请选择%s。") % tr(row["label"])
	return ""


func _start_ritual() -> void:
	_clear_hint()
	_browsing_ritual_recipes = false
	GameAudio.play(&"flip", 1.25)
	_ritual_running = true
	_ritual_failed = false
	_ritual_phase = _next_beat() - Rules.RITUAL_LEAD
	_primary.text = "引导符文"
	_set_feedback("光标进入标亮的弧段时引导魔力。")
	_refresh_instrument()


func _browse_ritual_recipes() -> void:
	_browsing_ritual_recipes = true
	_primary.text = _ritual_start_text()
	_refresh_instrument()
	_refresh_operation_hint()
	var spell := _choices.find_child("Choice_spell_%d" % _draft.get("spell", 0), true, false) as Button
	if spell != null:
		spell.grab_focus()
	_set_feedback("继续当前术式可保留进度。更换后重新引导。" if _ritual_hits() > 0 else "选择术式后启动法阵。")


func _ritual_start_text() -> String:
	return "继续引导" if _ritual_hits() > 0 else _lesson["action"]


func _refresh_spell_description() -> void:
	var selected: int = _draft.get("spell", -1)
	if selected < 0:
		Layout.fit_copy(_case_title, "选择术式", 12, 9)
		_set_case_copy("从配方簿选择一种术式，查看它的作用。")
	else:
		var options: Array = _lesson["options"]
		var label: String = options[0]["choices"][selected]
		Layout.fit_copy(_case_title, label, 12, 9)
		_set_case_copy(Rules.SPELL_DESCRIPTIONS.get(label, ""))


func _set_case_copy(text: String) -> void:
	Layout.fit_copy(_case_text, text, 10 if _exercise == &"alchemy" else 11)
	_case_text.tooltip_text = text


func _set_ritual_context() -> void:
	var expected: String = _lesson.get("spell_key", "")
	var choices: Array = _lesson["options"][0]["choices"]
	var answer: int = _lesson.get("correct", {}).get("spell", -1)
	if expected.is_empty() and answer >= 0 and answer < choices.size():
		expected = choices[answer]
	var title: String = _lesson["title"] if expected.is_empty() else "推荐术式"
	var context: String = _lesson["brief"]
	var spell: Label = %RecommendedSpell
	var description: Label = %CaseContextText
	spell.visible = not expected.is_empty()
	if spell.visible:
		Layout.fit_copy(spell, expected, 12, 10)
		spell.add_theme_color_override(&"font_color", Color("#f8e1a5"))
		spell.tooltip_text = expected
	else:
		var spare := description.position.y - spell.position.y
		description.position.y = spell.position.y
		description.size.y += spare
	Layout.fit_copy(%CaseContextTitle, title, 10)
	Layout.fit_copy(description, context, 10)
	description.tooltip_text = context


func _strike_rune() -> void:
	if not _in_ritual_window():
		_miss_rune("魔力没有对准符文。")
		return
	GameAudio.play(&"text", 1.0 + _ritual_hits() * 0.12)
	_instrument.pulse_rune(_ritual_slots[_ritual_hits()], true)
	_draft["ritual_hits"] += 1
	_publish_draft()
	if _ritual_hits() == Rules.RUNES:
		_ritual_running = false
		var problem := Rules.evaluate(_exercise, _draft, _lesson)
		if not problem.is_empty():
			_draft["ritual_hits"] = 0
			_publish_draft()
			_primary.text = _lesson["action"]
			_refresh_instrument()
			_register_mistake(problem)
			return
		_refresh_instrument()
		_complete()
	else:
		_set_feedback("符文已点亮。跟随光标移向下一枚。")
		_refresh_instrument()


func _miss_rune(message: String) -> void:
	_ritual_running = false
	_ritual_failed = true
	_primary.text = "继续引导" if _ritual_hits() > 0 else "重新引导"
	_instrument.pulse_rune(_ritual_slots[_ritual_hits()], false)
	_refresh_instrument()
	_register_mistake(tr(message) + (tr(" 已点亮的符文会保留。") if _ritual_hits() > 0 else tr(" 可以重试。")))


func _next_beat() -> float:
	return float(_ritual_slots[_ritual_hits()]) / Rules.RITUAL_SLOTS


func _set_ritual_mask(mask: int) -> void:
	_draft["ritual_mask"] = mask
	_ritual_slots = Rules.ritual_slots(mask)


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
			_instrument.show_spectrum(Rules.spectrum(_draft, _lesson), ready, animated)
		&"meal":
			_instrument.show_meal(_draft.get("dish", -1), _draft.get("seasoning", -1), animated)
		&"ritual":
			var show_board := not _browsing_ritual_recipes and (_ritual_running or _ritual_failed or _ritual_hits() > 0)
			if show_board != _ritual_board_visible:
				_ritual_board_visible = show_board
				Layout.ritual_screen(self, show_board)
				_set_ritual_context()
				_primary.grab_focus()
			_change_recipe.visible = show_board and not _ritual_running
			var armed := _in_ritual_window()
			if armed != _ritual_armed:
				_ritual_armed = armed
				if armed and ritual_ready_style:
					for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
						_primary.add_theme_stylebox_override(state, ritual_ready_style)
				else:
					Art.button_family(_primary, "info/inner/button_")
			_instrument.ritual_progress = _ritual_hits()
			_instrument.ritual_slots = _ritual_slots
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
		message = _ready_feedback() if missing.is_empty() else missing
	else:
		_status.text = "操作反馈"
	if _exercise == &"repair":
		color = Color("#692f24") if warning else (Color("#26522e") if success else Art.INK)
	elif _exercise == &"alchemy":
		color = Color("#7c2a45") if warning else (Color("#235847") if success else Layout.NIGHT_INK)
	_status.add_theme_color_override(&"font_color", color)
	_feedback.add_theme_color_override(&"font_color", color)
	if message != _feedback.text:
		Layout.fit_copy(_feedback, message, 10 if _exercise == &"alchemy" else 11)
		_feedback.tooltip_text = message
		if _feedback_tween:
			_feedback_tween.kill()
		_feedback.modulate.a = 0.76
		_feedback_tween = create_tween()
		_feedback_tween.tween_property(_feedback, "modulate:a", 1.0, 0.12)


func _ready_feedback() -> String:
	match _exercise:
		&"meal":
			return "餐食已选好，可以上菜。"
		&"alchemy":
			if not _is_drink():
				return "选材已齐，点击「光谱」查看结果。"
		&"ritual":
			if _ritual_hits() > 0:
				return "已点亮的符文会保留，可以继续引导。"
	return ""


func _success_feedback() -> String:
	match _exercise:
		&"repair":
			return "检查完成。" if _lesson["options"].is_empty() else "检修完成。"
		&"meal":
			return "餐食已送出。"
		&"ritual":
			return "术式已生效。"
		&"alchemy":
			return tr("%s完成。") % tr(_lesson["action"]) if _is_drink() else "药剂已炼成。"
	return "操作成功。"


func _publish_draft() -> void:
	draft_changed.emit(get_draft())


func get_draft() -> Dictionary:
	return _draft.duplicate()


func _leave() -> void:
	if _done:
		return
	set_process(false)
	_clear_hint()
	_ritual_running = false
	_publish_draft()
	exited.emit()


func _complete() -> void:
	_done = true
	set_process(false)
	_clear_hint()
	_primary.disabled = true
	_exit_button.disabled = true
	_change_recipe.hide()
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
	_set_feedback(_success_feedback(), false, true)
	var duration: float = COMPLETION_BEATS[_exercise]
	if _exercise != &"alchemy":
		_instrument.play_completion(duration)
	if _exercise in [&"meal", &"repair"]:
		_show_stamp("training/" + String(_exercise) + "-done")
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
