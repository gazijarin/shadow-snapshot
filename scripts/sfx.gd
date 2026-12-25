class_name Sfx
extends Node
## Tiny synthesized sound effects, so the project needs no audio files.
## Swap in your own .wav files later if you like.

const RATE := 22050

var _players := {}


func _ready() -> void:
	_add_tones("coin", [988.0, 1319.0], 0.07)
	_add_tones("clear", [523.0, 659.0, 784.0, 1047.0], 0.09)
	_add_tones("deny", [196.0, 147.0], 0.11)
	_add_noise("snap", 0.09)
	_add_tones("tick", [1600.0], 0.035)
	_add_tones("zap", [880.0, 620.0, 440.0, 260.0], 0.05)


func play(sound: String) -> void:
	if _players.has(sound):
		_players[sound].play()


func _add_tones(sound: String, notes: Array, note_len: float) -> void:
	var data := PackedByteArray()
	for f in notes:
		var n := int(RATE * note_len)
		for i in n:
			var env := 1.0 - float(i) / n
			_push_sample(data, sin(TAU * f * i / RATE) * env * 0.35)
	_register(sound, data)


func _add_noise(sound: String, length: float) -> void:
	# A shutter-like click: a short burst of noise that dies away fast.
	var data := PackedByteArray()
	var n := int(RATE * length)
	for i in n:
		var env := pow(1.0 - float(i) / n, 3.0)
		_push_sample(data, randf_range(-1.0, 1.0) * env * 0.5)
	_register(sound, data)


func _push_sample(data: PackedByteArray, s: float) -> void:
	var v := int(clampf(s, -1.0, 1.0) * 32767.0)
	data.append(v & 0xFF)
	data.append((v >> 8) & 0xFF)


func _register(sound: String, data: PackedByteArray) -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	var p := AudioStreamPlayer.new()
	p.stream = wav
	add_child(p)
	_players[sound] = p
