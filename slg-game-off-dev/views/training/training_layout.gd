extends RefCounted

const Art := preload("res://views/ui/ui_art.gd")

const DAY_INK := Color("#3b2b23")
const NIGHT_INK := Color("#2f2b48")
const ALCHEMY_ORIGIN := Vector2(74, 28)
const ALCHEMY_GRID := Rect2(282, 74, 168, 50)
const ALCHEMY_PREVIEW := Rect2(325, 56, 82, 15)
const ALCHEMY_TRAYS := {"base": 70, "catalyst": 140, "sample": 210}
const RECIPE_BOOK := Rect2(197, 17, 247, 326)
const RITUAL_BOARD := Rect2(180, 24, 282, 309)
static var _ritual_note: StyleBoxTexture

static func paint(panel: Control, exercise: StringName) -> void:
	var inner := exercise in [&"ritual", &"alchemy"]
	var night := Art.INNER_LIGHT if inner else Art.TEXT_LIGHT
	var exit_button: Button = panel.get_node("%ExitTraining")
	Art.button_family(exit_button, "info/" + Art.world_folder(inner) + "/button_")
	Art.button_text(exit_button, night if inner else DAY_INK)
	for name in ["TrainingTitle", "CaseTitle", "CaseText", "CaseContextTitle", "CaseContextText", "Guide", "TrainingStatus", "TrainingFeedback"]:
		var label: Label = panel.get_node("%" + name)
		label.add_theme_color_override(&"font_color", night if inner else DAY_INK)
		label.hide()
	panel.get_node("%Inspect").hide()
	panel.get_node("%ResultIcon").hide()
	panel.get_node("%CalibrationFrame").hide()
	panel.get_node("%ConsultDrawing").hide()
	panel.get_node("%ConsultPaper").hide()
	match exercise:
		&"meal":
			paint_panel(panel, "TrainingFrame", "training/meal-panel", Rect2(56, 20, 528, 310))
			paint_panel(panel, "CaseArt", "training/meal-message", Rect2(102, 62, 421, 77))
			place(panel, "Instrument", Rect2(149, 76, 47, 50))
			place(panel, "CaseTitle", Rect2(210, 78, 244, 16))
			place(panel, "CaseText", Rect2(210, 98, 257, 33))
			place(panel, "TrainingFeedback", Rect2(105, 312, 305, 18))
			place(panel, "PrimaryAction", Rect2(424, 222, 142, 130))
			place(panel, "ExitTraining", Rect2(516, 30, 42, 23))
			place(panel, "ResultIcon", Rect2(480, 89, 25, 25), false)
		&"repair":
			paint_panel(panel, "TrainingFrame", "training/repair-panel", Rect2(51, 20, 540, 317))
			paint_panel(panel, "CaseArt", "training/repair-diagram-paper", Rect2(238, 86, 144, 208))
			place(panel, "TrainingTitle", Rect2(135, 60, 351, 24))
			place(panel, "CaseTitle", Rect2(248, 179, 123, 17))
			place(panel, "CaseText", Rect2(248, 198, 124, 87))
			place(panel, "Instrument", Rect2(266, 101, 108, 73))
			place(panel, "Inspect", Rect2(89, 94, 136, 64))
			place(panel, "TrainingFeedback", Rect2(103, 178, 110, 105))
			place(panel, "PrimaryAction", Rect2(259, 297, 104, 29))
			place(panel, "ExitTraining", Rect2(511, 62, 44, 24))
			place(panel, "ResultIcon", Rect2(194, 249, 24, 24), false)
		&"ritual":
			ritual_screen(panel, false)
		&"alchemy":
			paint_panel(panel, "TrainingFrame", "alchemy/workshop_panel", alchemy_rect(Rect2(0, 0, 492, 295)))
			place(panel, "TrainingTitle", alchemy_rect(Rect2(105, 29, 282, 20)))
			paint_panel(panel, "CalibrationFrame", "alchemy/calibration_frame", alchemy_rect(Rect2(274, 52, 184, 85)))
			place(panel, "Instrument", alchemy_rect(ALCHEMY_GRID))
			paint_panel(panel, "CaseArt", "alchemy/consultation_panel", alchemy_rect(Rect2(274, 141, 184, 119)))
			paint_panel(panel, "ConsultPaper", "alchemy/consultation_note", alchemy_rect(Rect2(280, 147, 172, 107)))
			place(panel, "CaseTitle", alchemy_rect(Rect2(303, 150, 84, 15)))
			place(panel, "ConsultDrawing", alchemy_rect(Rect2(389, 152, 51, 14)))
			place(panel, "CaseText", alchemy_rect(Rect2(302, 166, 142, 40)))
			for name in ["CaseTitle", "CaseText"]:
				panel.get_node("%" + name).add_theme_color_override(&"font_color", NIGHT_INK)
			place(panel, "TrainingFeedback", alchemy_rect(Rect2(292, 209, 150, 37)))
			place(panel, "PrimaryAction", alchemy_rect(Rect2(184, 262, 122, 42)))
			place(panel, "ExitTraining", alchemy_rect(Rect2(414, 28, 45, 20)))
	var feedback: Label = panel.get_node("%TrainingFeedback")
	feedback.add_theme_font_size_override(&"font_size", 10 if exercise == &"alchemy" else 11)
	feedback.add_theme_color_override(&"font_outline_color", Color("#2f2023"))
	feedback.add_theme_constant_override(&"outline_size", 0 if exercise in [&"repair", &"alchemy"] else 2)


static func ritual_screen(panel: Control, active: bool) -> void:
	paint_panel(panel, "TrainingFrame", "rhythm/qte_panel" if active else "recipe/recipe_panel",
		RITUAL_BOARD if active else RECIPE_BOOK)
	if _ritual_note == null:
		_ritual_note = Art.frame("info/inner/info_board", 9, Vector4.ZERO).duplicate() as StyleBoxTexture
		# Keep the divider between the title and the expandable note body.
		_ritual_note.texture_margin_top = 43.0
	place(panel, "CaseArt", Rect2(17, 66, 155, 180)).add_theme_stylebox_override(&"panel", _ritual_note)
	panel.get_node("%Choices").visible = not active
	place(panel, "TrainingTitle", Rect2(212, 33, 214, 20), not active)
	place(panel, "CaseTitle", Rect2(32, 83, 125, 19))
	place(panel, "CaseText", Rect2(32, 113, 125, 52))
	place(panel, "CaseContextTitle", Rect2(32, 172, 125, 14))
	place(panel, "CaseContextText", Rect2(32, 187, 125, 48)).add_theme_constant_override(&"line_spacing", -2)
	place(panel, "Instrument", Rect2(210, 77, 220, 219), active)
	place(panel, "PrimaryAction", Rect2(476, 272, 124, 33))
	place(panel, "ExitTraining", Rect2(476, 39, 62, 26))
	place(panel, "ChangeRecipe", Rect2(476, 75, 88, 26), active)
	place(panel, "Guide", Rect2(476, 122, 135, 78), active)
	place(panel, "TrainingFeedback", Rect2(476, 210, 130, 60))


static func alchemy_context(panel: Control, text_only_note: bool, drink: bool, has_sample: bool) -> void:
	if text_only_note or drink:
		panel.get_node("%ConsultDrawing").hide()
		place(panel, "CaseTitle", alchemy_rect(Rect2(303, 150, 137, 14)))
		place(panel, "CaseText", alchemy_rect(Rect2(302, 164, 142, 43)))
	if drink:
		panel.get_node("%Instrument").hide()
		place(panel, "Guide", alchemy_rect(Rect2(286, 65, 160, 49)))
	elif not has_sample:
		place(panel, "Guide", alchemy_rect(Rect2(35, 204, 212, 35)))


static func alchemy_rect(rect: Rect2) -> Rect2:
	return Rect2(rect.position + ALCHEMY_ORIGIN, rect.size)


static func paint_panel(panel: Control, name: String, art: String, rect: Rect2) -> void:
	var target := place(panel, name, rect)
	Art.panel(target, art, 0, Vector4.ZERO)


static func place(panel: Control, name: String, rect: Rect2, shown := true) -> Control:
	var target: Control = panel.get_node("%" + name)
	target.position = rect.position
	target.size = rect.size
	target.visible = shown
	return target


static func choice_space(exercise: StringName, field: String) -> Rect2:
	match exercise:
		&"meal":
			return Rect2(189, 151, 335, 79) if field == "dish" else Rect2(168, 247, 246, 56)
		&"repair":
			return Rect2(393, 90 if field == "part" else 186, 145, 86)
		&"ritual":
			return Rect2(217, 56, 206, 269)
		&"alchemy":
			return alchemy_rect(Rect2(32, ALCHEMY_TRAYS[field], 224, 49))
	return Rect2()
