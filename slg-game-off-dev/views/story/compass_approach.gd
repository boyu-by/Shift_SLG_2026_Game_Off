extends RefCounted

const WALK_SHEET := preload("res://assets/art/story/protagonist_walk.png")
const CYCLE := [0, 1, 2, 1]


static func play(canvas: Node, inner: bool) -> void:
	if not is_instance_valid(canvas) or not canvas.is_inside_tree():
		return
	var actor := Sprite2D.new()
	actor.name = "CompassBearer"
	actor.texture = WALK_SHEET
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	actor.hframes = 3
	actor.vframes = 2
	actor.frame = 4
	actor.flip_h = true
	actor.modulate = Color("#e1dcef") if inner else Color.WHITE
	actor.offset = Vector2(0, -11)
	actor.scale = Vector2(1.4, 1.4)
	actor.z_index = 4
	var from := Vector2(360, 265)
	var to := Vector2(320, 206)
	actor.position = from
	canvas.add_child(actor)

	var walk := canvas.create_tween()
	walk.tween_method(func(progress: float) -> void:
		actor.position = from.lerp(to, progress).round()
		actor.frame = 3 + CYCLE[int(progress * 11.0) % CYCLE.size()]
	, 0.0, 1.0, 1.16)
	walk.tween_property(actor, "frame", 4, 0.05)
	walk.tween_interval(0.22)
	walk.tween_property(actor, "modulate:a", 0.0, 0.2)
	await walk.finished
	actor.queue_free()
