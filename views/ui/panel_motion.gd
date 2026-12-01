extends RefCounted

const REVEAL := &"panel_entrance"


static func reveal(panel: Control, duration := 0.18) -> void:
	if panel.has_meta(REVEAL):
		var previous: Tween = panel.get_meta(REVEAL)
		previous.kill()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE * 0.984
	panel.modulate.a = 0.18
	var tween := panel.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "modulate:a", 1.0, duration)
	tween.tween_property(panel, "scale", Vector2.ONE, duration)
	tween.finished.connect(panel.remove_meta.bind(REVEAL))
	panel.set_meta(REVEAL, tween)
