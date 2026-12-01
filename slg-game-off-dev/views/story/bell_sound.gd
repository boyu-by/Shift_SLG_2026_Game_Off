extends RefCounted

const SAMPLE_RATE := 22050
const LENGTH := 2.25
const PARTIALS := [
	Vector3(219.5, 0.33, 2.3),
	Vector3(331.0, 0.22, 3.5),
	Vector3(442.1, 0.12, 5.2),
	Vector3(557.5, 0.09, 7.1),
	Vector3(1106.0, 0.06, 9.0),
]
static var _stream: AudioStreamWAV


static func ring(scene: Node, volume_db := -9.0) -> AudioStreamPlayer:
	if scene == null or not scene.is_inside_tree():
		return null
	if _stream == null:
		var samples := PackedByteArray()
		var frame_count := int(LENGTH * SAMPLE_RATE)
		samples.resize(frame_count * 2)
		for frame in frame_count:
			var time := float(frame) / SAMPLE_RATE
			var signal_value := 0.0
			for partial: Vector3 in PARTIALS:
				signal_value += partial.y * sin(TAU * partial.x * time) * exp(-partial.z * time)
			var gain := minf(time / 0.012, 1.0) * clampf((LENGTH - time) / 0.3, 0.0, 1.0)
			samples.encode_s16(frame * 2, int(signal_value * gain * 24500.0))
		_stream = AudioStreamWAV.new()
		_stream.format = AudioStreamWAV.FORMAT_16_BITS
		_stream.mix_rate = SAMPLE_RATE
		_stream.data = samples
	var player := AudioStreamPlayer.new()
	player.stream = _stream
	player.volume_db = volume_db
	scene.add_child(player)
	player.finished.connect(player.queue_free)
	player.tree_exiting.connect(player.stop)
	player.play()
	return player
