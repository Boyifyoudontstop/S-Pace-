extends AudioStreamPlayer
## Procedural station audio: low hum, alarm klaxon, breach hiss, typewriter blips, four-note signal.
var gen: AudioStreamGenerator
var pb: AudioStreamGeneratorPlayback
var rate := 22050.0
var t := 0.0
var hum := 1.0          # 0..1 power level
var alarm := false
var hiss := 0.0         # 0..1
var _blips: Array = []  # {f, left, total}
var _notes: Array = []
var _lp := 0.0

func _ready() -> void:
	gen = AudioStreamGenerator.new()
	gen.mix_rate = rate
	gen.buffer_length = 0.25
	stream = gen
	volume_db = -8.0
	play()
	pb = get_stream_playback() as AudioStreamGeneratorPlayback

func blip() -> void:
	_blips.append({"f": 1500.0 + randf() * 500.0, "left": 0.03, "total": 0.03})

func thump() -> void:
	_blips.append({"f": 55.0, "left": 0.5, "total": 0.5})

func signal_notes() -> void:
	var fs := [392.0, 523.25, 440.0, 293.66]
	for i in 4:
		_notes.append({"f": fs[i], "start": t + 0.9 * i, "len": 0.8})

func _process(_d: float) -> void:
	if pb == null:
		return
	var n := pb.get_frames_available()
	var inv := 1.0 / rate
	for i in n:
		t += inv
		var v := 0.0
		v += sin(TAU * 50.0 * t) * 0.10 * hum + sin(TAU * 100.5 * t) * 0.05 * hum + sin(TAU * 151.0 * t) * 0.02 * hum
		v += sin(TAU * 38.0 * t) * 0.04
		if alarm:
			var ph := fmod(t, 1.0)
			var f := 620.0 + 260.0 * (1.0 if ph < 0.5 else 0.0)
			v += (1.0 if sin(TAU * f * t) > 0.0 else -1.0) * 0.045 * (1.0 - ph * 0.5)
		if hiss > 0.0:
			_lp = lerpf(_lp, randf() * 2.0 - 1.0, 0.45)
			v += _lp * 0.12 * hiss
		for b in _blips:
			if b["left"] > 0.0:
				var k: float = b["left"] / b["total"]
				v += sin(TAU * float(b["f"]) * t) * 0.08 * k
				b["left"] = float(b["left"]) - inv
		for nt in _notes:
			var a := t - float(nt["start"])
			if a > 0.0 and a < float(nt["len"]):
				v += sin(TAU * float(nt["f"]) * t) * 0.12 * (1.0 - a / float(nt["len"]))
		pb.push_frame(Vector2(v, v))
	if not _blips.is_empty() and _blips[0]["left"] <= 0.0:
		_blips = _blips.filter(func(b): return b["left"] > 0.0)
