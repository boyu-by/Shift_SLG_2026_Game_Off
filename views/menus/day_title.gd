extends ColorRect

const Art := preload("res://views/ui/ui_art.gd")

var _needle_angle := -0.92
var _ink := Color("#edc695")

@onready var _stack: VBoxContainer = $Center/Stack
@onready var _dial: Control = $Center/Stack/Dial
@onready var _plate: PanelContainer = $Center/Stack/Plate
@onready var _heading: Label = %DayHeading


func _ready() -> void:
	modulate.a = 0.0
	_dial.draw.connect(_draw_dial)


func play(titles: Array[String], inner: bool) -> void:
	_ink = Color("#d8c5f0") if inner else Color("#f0cca0")
	color = Color("#161525d9") if inner else Color("#211914d9")
	var popup := "new_hud/" + Art.world_folder(inner) + "/popup_panel"
	Art.panel(_plate, popup, 14, Vector4(24, 13, 24, 13))
	_heading.add_theme_color_override(&"font_color", _ink)
	_heading.add_theme_color_override(&"font_outline_color", Color("#201827"))
	_heading.add_theme_constant_override(&"outline_size", 4)
	_stack.modulate.a = 0.0
	var dim := create_tween().set_trans(Tween.TRANS_SINE)
	dim.tween_property(self, "modulate:a", 1.0, 0.18)
	for title in titles:
		_heading.text = title
		_set_needle(-0.92)
		var beat := create_tween().set_trans(Tween.TRANS_SINE)
		beat.tween_property(_stack, "modulate:a", 1.0, 0.18)
		beat.parallel().tween_method(_set_needle, -0.92, 0.38, 0.49).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		beat.tween_interval(0.28)
		beat.tween_property(_stack, "modulate:a", 0.0, 0.18)
		await beat.finished
	var reveal := create_tween().set_trans(Tween.TRANS_SINE)
	reveal.tween_property(self, "modulate:a", 0.0, 0.14)
	await reveal.finished


func _set_needle(radians: float) -> void:
	_needle_angle = radians
	_dial.queue_redraw()


func _draw_dial() -> void:
	var center := (_dial.size * 0.5).round()
	var softened := Color(_ink, 0.40)
	_dial.draw_circle(center, 28.0, Color("#181421"))
	_dial.draw_arc(center, 26.0, 0.0, TAU, 60, softened, 1.0, true)
	_dial.draw_arc(center, 22.0, 0.0, TAU, 56, _ink, 1.5, true)
	for index in 12:
		var unit := Vector2.UP.rotated(TAU * float(index) / 12.0)
		_dial.draw_line(center + unit * (15.5 if index % 3 == 0 else 17.7), center + unit * 20.0,
			_ink if index % 3 == 0 else softened, 1.4, true)
	var needle := Vector2.UP.rotated(_needle_angle)
	var side := needle.orthogonal()
	_dial.draw_colored_polygon(PackedVector2Array([
		center - needle * 7.0, center + side * 3.0, center + needle * 17.0, center - side * 3.0,
	]), _ink)
	_dial.draw_circle(center, 3.0, _ink.lightened(0.30))
