extends Node
## Procedural audio synthesis & Android haptic feedback manager.
## Generates crisp AudioStreamWAV effects at startup so no external audio files are required.

var _players: Dictionary = {}
var _streams: Dictionary = {}


func _ready() -> void:
	_streams["slide"] = _make_tone(220.0, 290.0, 0.06, 0.18)
	_streams["collide"] = _make_tone(120.0, 80.0, 0.07, 0.22)
	_streams["gate_exit"] = _make_chord([523.25, 659.25, 783.99], 0.22, 0.25)
	_streams["win"] = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.45, 0.28)
	_streams["click"] = _make_tone(640.0, 720.0, 0.04, 0.16)
	_streams["reward"] = _make_chord([659.25, 880.0, 1174.66], 0.30, 0.24)
	_streams["crack"] = _make_tone(420.0, 180.0, 0.10, 0.25)

	for key in _streams.keys():
		var player := AudioStreamPlayer.new()
		player.stream = _streams[key]
		add_child(player)
		_players[key] = player


func _play(key: String) -> void:
	if not bool(SaveManager.data.get("sound_enabled", true)):
		return
	if _players.has(key):
		var player: AudioStreamPlayer = _players[key]
		player.play()


func play_slide() -> void:
	_play("slide")


func play_collide() -> void:
	_play("collide")
	trigger_haptic(12)


func play_gate_exit() -> void:
	_play("gate_exit")
	trigger_haptic(22)


func play_win() -> void:
	_play("win")
	trigger_haptic(35)


func play_click() -> void:
	_play("click")


func play_reward() -> void:
	_play("reward")
	trigger_haptic(20)


func play_crack() -> void:
	_play("crack")
	trigger_haptic(25)


func trigger_haptic(duration_ms: int = 18) -> void:
	if not bool(SaveManager.data.get("haptics_enabled", true)):
		return
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(duration_ms)


func _make_tone(freq_start: float, freq_end: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var count := int(duration * sample_rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(max(1, count - 1))
		var freq := lerpf(freq_start, freq_end, t)
		var env := (1.0 - t) * minf(1.0, t * 18.0)
		phase += TAU * freq / float(sample_rate)
		var sample := int(clampf(sin(phase) * env * volume, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.data = bytes
	return wav


func _make_chord(freqs: Array, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var count := int(duration * sample_rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(max(1, count - 1))
		var env := pow(1.0 - t, 1.4) * minf(1.0, t * 24.0)
		var acc := 0.0
		for j in range(freqs.size()):
			var f := float(freqs[j])
			var delay := float(j) * 0.04
			if t >= delay:
				acc += sin(TAU * f * (float(i) / float(sample_rate)))
		acc /= float(max(1, freqs.size()))
		var sample := int(clampf(acc * env * volume, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.data = bytes
	return wav
