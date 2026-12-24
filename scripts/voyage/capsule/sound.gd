extends RefCounted
## Every noise the capsule makes, worked out once and shared.
const RATE := 22050
static var _made := {}

static func get_sound(kind: String) -> AudioStreamWAV:
	if _made.has(kind):
		return _made[kind]
	var secs: float = {"jet": 1.6, "fan": 1.0, "hiss": 1.2, "clunk": 0.5, "knock": 0.16, "tick": 0.05, "squeak": 0.16, "spark": 0.22, "chime": 1.2, "bang": 0.9, "door": 0.9, "reel": 0.6}[kind]
	var n := int(secs * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var low := 0.0
	var low2 := 0.0
	var loop := kind in ["jet", "fan", "reel"]
	for i in n:
		var t := float(i) / RATE
		var left := 1.0 - float(i) / n
		var w := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match kind:
			"jet":
				low += (w - low) * 0.06
				low2 += (low - low2) * 0.2
				v = low2 * 2.6
			"fan":
				low += (w - low) * 0.15
				v = low * 0.22 + sin(TAU * 60.0 * t) * 0.16 + sin(TAU * 121.0 * t) * 0.07 * (0.6 + 0.4 * sin(TAU * 8.0 * t))
			"reel": v = (0.35 if fposmod(t, 0.05) < 0.004 else 0.0) * w + sin(TAU * 180.0 * t) * 0.05
			"hiss":
				low += (w - low) * 0.5
				v = (w - low) * left * left * 0.6
			"clunk": v = (sin(TAU * 72.0 * t) * exp(-t * 11.0) + sin(TAU * 311.0 * t) * exp(-t * 24.0) * 0.4 + w * exp(-t * 90.0) * 0.4) * 0.8
			"knock": v = (sin(TAU * 190.0 * t) + sin(TAU * 433.0 * t) * 0.5) * exp(-t * 38.0) * 0.6
			"tick": v = (w * 0.4 + sin(TAU * 2100.0 * t)) * exp(-t * 130.0) * 0.45
			"squeak": v = sin(TAU * (640.0 + 260.0 * sin(t * 30.0)) * t) * left * 0.14 + w * 0.04 * left
			"spark": v = w * (1.0 if rng.randf() < 0.25 else 0.1) * left * 0.6
			"chime": v = (sin(TAU * 523.25 * t) + sin(TAU * 784.0 * maxf(0.0, t - 0.14)) * (1.0 if t > 0.14 else 0.0)) * exp(-t * 4.0) * 0.22
			"bang":
				low += (w - low) * 0.12
				v = (sin(TAU * (52.0 - 14.0 * t) * t) * 0.8 + low * 1.4) * exp(-t * 6.0)
			"door":
				low += (w - low) * 0.08
				v = low * 1.2 * sin(PI * left) + (0.3 if fposmod(t, 0.11) < 0.006 else 0.0) * w
		if loop:   # fade the ends into each other
			v *= 1.0 if kind == "fan" else minf(1.0, minf(float(i), float(n - i)) / 900.0 * 0.5 + 0.5)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = n
	_made[kind] = s
	return s
