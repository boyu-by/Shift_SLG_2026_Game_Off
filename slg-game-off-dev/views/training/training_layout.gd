extends RefCounted

const Art := preload("res://views/ui/ui_art.gd")

const DAY_INK := Color("#3b2b23")
const NIGHT_INK := Color("#2f2b48")
const ALCHEMY_TRACK := Rect2(117, 74, 402, 25)
const RECIPE_BOOK := Rect2(197, 17, 247, 326)
const RITUAL_BOARD := Rect2(180, 24, 282, 309)
static var _ritual_note: StyleBoxTexture

static func paint(panel: Control, exercise: StringName) -> void:
	var inner := exercise in [&"ritual", &"alchemy"]
	var night := Art.INNER_LIGHT if inner else Art.TEXT_LIGHT
	var exit_button: Button = panel.get_node("%ExitTraining")
	Art.button_family(exit_button, "info/" + Art.world_folder(inner) + "/button_")
	Art.button_text(exit_button, night if inner else DAY_INK)
	for name in ["TrainingTitle", "CaseTitle", "CaseText", "Guide", "TrainingStatus", "TrainingFeedback"]:
		var label: Label = panel.get_node("%" + name)
		label.add_theme_color_override(&"font_color", night if inner else DAY_INK)
		label.hide()
	panel.get_node("%Inspect").hide()
	panel.get_node("%ResultIcon").hide()
	panel.get_node("%IngredientTrays").hide()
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
			paint_panel(panel, "TrainingFrame", "alchemy/workshop_panel", Rect2(50, 19, 536, 325))
			place(panel, "TrainingTitle", Rect2(112, 55, 380, 17))
			paint_panel(panel, "CaseArt", "alchemy/consultation_panel", Rect2(383, 124, 171, 165))
			place(panel, "Instrument", ALCHEMY_TRACK)
			paint_panel(panel, "ConsultPaper", "alchemy/consultation_note", Rect2(394, 136, 150, 143))
			place(panel, "CaseTitle", Rect2(404, 146, 134, 16))
			place(panel, "ConsultDrawing", Rect2(402, 164, 132, 22))
			place(panel, "CaseText", Rect2(407, 186, 126, 83))
			for name in ["CaseTitle", "CaseText"]:
				panel.get_node("%" + name).add_theme_color_override(&"font_color", NIGHT_INK)
			place(panel, "TrainingFeedback", Rect2(93, 294, 225, 35))
			place(panel, "ResultIcon", Rect2(322, 288, 34, 40), false)
			place(panel, "PrimaryAction", Rect2(433, 302, 119, 27))
			place(panel, "ExitTraining", Rect2(521, 53, 45, 24))
	# Local result messages may be longer than the base frame label.
	var feedback: Label = panel.get_node("%TrainingFeedback")
	feedback.add_theme_color_override(&"font_outline_color", Color("#2f2023"))
	feedback.add_theme_constant_override(&"outline_size", 2 if exercise != &"repair" else 0)


static func ritual_screen(panel: Control, active: bool) -> void:
	paint_panel(panel, "TrainingFrame", "rhythm/qte_panel" if active else "recipe/recipe_panel",
		RITUAL_BOARD if active else RECIPE_BOOK)
	if _ritual_note == null:
		_ritual_note = Art.frame("info/inner/info_board", 9, Vector4.ZERO).duplicate() as StyleBoxTexture
		# Keep the divider between the title and the expandable note body.
		_ritual_note.texture_margin_top = 43.0
	place(panel, "CaseArt", Rect2(17, 66, 155, 158)).add_theme_stylebox_override(&"panel", _ritual_note)
	panel.get_node("%Choices").visible = not active
	place(panel, "TrainingTitle", Rect2(212, 33, 214, 20), not active)
	place(panel, "CaseTitle", Rect2(32, 83, 125, 19))
	place(panel, "CaseText", Rect2(32, 114, 125, 94))
	place(panel, "Instrument", Rect2(210, 77, 220, 219), active)
	place(panel, "PrimaryAction", Rect2(476, 272, 124, 33))
	place(panel, "ExitTraining", Rect2(476, 39, 62, 26))
	place(panel, "Guide", Rect2(476, 122, 135, 78), active)
	place(panel, "TrainingFeedback", Rect2(476, 210, 130, 60))


static func alchemy_context(panel: Control, extended_note: bool, drink: bool) -> void:
	if extended_note or drink:
		panel.get_node("%ConsultDrawing").hide()
		place(panel, "CaseText", Rect2(405, 165, 129, 107))
	if drink:
		panel.get_node("%Instrument").hide()
		place(panel, "Guide", Rect2(117, 78, 402, 24))


static func paint_panel(panel: Control, name: String, art: String, rect: Rect2) -> void:
	var target := place(panel, name, rect)
	Art.panel(target, art, 0, Vector4.ZERO)


static func place(panel: Control, name: String, rect: Rect2, shown := true) -> Control:
	var target: Control = panel.get_node("%" + name)
	target.position = rect.position
	target.size = rect.size
	target.visible = shown
	return target


static func choice_space(exercise: StringName, field: String, row_index: int, rows: int) -> Rect2:
	match exercise:
		&"meal":
			return Rect2(189, 151, 335, 79) if field == "dish" else Rect2(168, 247, 246, 56)
		&"repair":
			return Rect2(393, 90 if field == "part" else 186, 145, 86)
		&"ritual":
			return Rect2(217, 56, 206, 269)
		&"alchemy":
			var stride := 59 if rows <= 3 else 43
			return Rect2(91, 122 + row_index * stride, 279, stride - 8)
	return Rect2()
