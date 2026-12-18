class_name Sfx
extends Node
## Procedural sounds (no audio files): gunshots, explosion, siren, cash, splash, engine hum.
## play(name, pos) uses a pool of 3D players; loops are created with make_loop().

static var bank := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _ui := AudioStreamPlayer.new()

const RATE := 22050

func _ready() -> void:
	if bank.is_empty():
		bank.pistol = _shot(0.32, 1.0, 900.0)
		bank.smg = _shot(0.18, 0.8, 1400.0)
		bank.rifle = _shot(0.45, 1.0, 700.0)
		bank.explosion = _shot(2.2, 1.0, 180.0)
		bank.impact = _shot(0.06, 0.4, 3000.0)
		bank.cash = _tone([1318.0, 1760.0], 0.35)
		bank.splash = _shot(0.6, 0.5, 2200.0)
		bank.siren = _siren()
	for i in 16:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 12.0
		p.max_distance = 400.0
		add_child(p)
		_pool.append(p)
	add_child(_ui)

func play(n: String, at: Vector3, vol := 0.0) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = bank[n]
			p.volume_db = vol
			p.global_position = at
			p.pitch_scale = randf_range(0.92, 1.08)
			p.play()
			return

func ui(n: String) -> void:
	_ui.stream = bank[n]
	_ui.play()

## A looping 3D player attached to `parent` (e.g. a siren on a patrol car).
static func make_loop(parent: Node3D, n: String, vol := 0.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = bank[n]
	p.volume_db = vol
	p.unit_size = 15.0
	p.max_distance = 500.0
	parent.add_child(p)
	return p

static func _wav(data: PackedByteArray, loop := false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = data.size() / 2
	return w

## Noise burst through a one-pole low-pass with an exponential decay and a low thump.
static func _shot(len: float, vol: float, cutoff: float) -> AudioStreamWAV:
	var n := int(len * RATE)
	var d := PackedByteArray()
	d.resize(n * 2)
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += a * (randf() * 2.0 - 1.0 - y)
		var env := exp(-t * 7.0 / len)
		var thump := sin(TAU * 55.0 * t) * exp(-t * 18.0)
		var s := clampf((y * 2.2 + thump * 0.8) * env * vol, -1.0, 1.0)
		d.encode_s16(i * 2, int(s * 30000))
	return _wav(d)

static func _tone(freqs: Array, len: float) -> AudioStreamWAV:
	var n := int(len * RATE)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var f: float = freqs[0] if t < len * 0.4 else freqs[1]
		d.encode_s16(i * 2, int(sin(TAU * f * t) * exp(-t * 6.0) * 16000))
	return _wav(d)

static func _siren() -> AudioStreamWAV:
	var n := RATE * 2
	var d := PackedByteArray()
	d.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 700.0 + 500.0 * (0.5 - 0.5 * cos(PI * t))  # wail up and down over 2 s
		ph += TAU * f / RATE
		d.encode_s16(i * 2, int((sin(ph) * 0.7 + sin(ph * 2.0) * 0.2) * 12000))
	return _wav(d, true)
