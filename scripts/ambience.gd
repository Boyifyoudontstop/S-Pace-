extends AudioStreamPlayer
## Procedural, music-free ambience: a deep drone pad, a slow theremin-ish voice that wanders a
## pentatonic scale (more present the higher you are), engine rumble tied to throttle in air.
## Pure synthesis through AudioStreamGenerator; silent no-op if no playback available.

var gen: AudioStreamGenerator
var pb: AudioStreamGeneratorPlayback
var rate := 22050.0
var ph := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var lead_ph := 0.0
var lead_f := 220.0
var lead_target := 220.0
var vib_ph := 0.0
var t := 0.0
var next_note := 0.0
var scale := [0.0, 2.0, 4.0, 7.0, 9.0, 12.0, 14.0, 16.0]
var echo := PackedFloat32Array()
var echo_i := 0
var noise_lp := 0.0
# set by the game each frame
var space := 0.0
var throttle := 0.0
var speed_norm := 0.0
var sw_age := -1.0
var sw_root := 110.0
var sw_ph := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var sw_gain := 1.0

## Milestone swell: a slow, bright stacked chord (root, fifth, octave, major ninth/tenth) that blooms and fades.
func swell(root_hz := 110.0, gain := 1.0) -> void:
	sw_age = 0.0
	sw_root = root_hz
	sw_gain = gain

func _ready() -> void:
	gen = AudioStreamGenerator.new()
	gen.mix_rate = rate
	gen.buffer_length = 0.3
	stream = gen
	volume_db = -6.0
	echo.resize(int(rate * 0.43))
	play()
	pb = get_stream_playback() as AudioStreamGeneratorPlayback

func _process(delta: float) -> void:
	if pb == null:
		return
	var n := pb.get_frames_available()
	var buf := PackedVector2Array()
	buf.resize(n)
	var dt := 1.0 / rate
	for i in n:
		t += dt
		if t >= next_note:
			var deg: int = scale[randi() % scale.size()]
			lead_target = 110.0 * pow(2.0, deg / 12.0)
			next_note = t + randf_range(3.5, 8.0)
		lead_f = lerpf(lead_f, lead_target, dt * 2.2)
		vib_ph += dt * 5.2
		var vib := 1.0 + 0.012 * sin(vib_ph * TAU) * (0.4 + 0.6 * space)
		lead_ph = fmod(lead_ph + lead_f * vib * dt, 1.0)
		var lead := sin(lead_ph * TAU) + 0.25 * sin(lead_ph * TAU * 2.0)
		var swl := 0.5 + 0.5 * sin(t * 0.19)
		var lead_amp := 0.05 + 0.10 * space * swl
		# drone pad: root + fifth + octave, slowly detuned
		var d := 0.0
		var freqs := [55.0, 82.41, 110.3, 164.9, 220.5, 55.4]
		for k in 6:
			ph[k] = fmod(ph[k] + freqs[k] * dt, 1.0)
			d += sin(ph[k] * TAU) * (0.5 / (1.0 + k * 0.4))
		var pad := d * (0.07 + 0.05 * space) * (0.75 + 0.25 * sin(t * 0.11 + 1.0))
		# engine rumble (air): low-passed noise
		noise_lp += (randf() * 2.0 - 1.0 - noise_lp) * 0.04
		var rumble := noise_lp * 0.9 * throttle * (1.0 - space * 0.7) * (1.0 + speed_norm)
		var sw := 0.0
		if sw_age >= 0.0:
			sw_age += dt
			var env := smoothstep(0.0, 3.0, sw_age) * exp(-maxf(sw_age - 3.5, 0.0) / 3.2)
			var ratios := [1.0, 1.5, 2.0, 2.5, 3.0, 4.0]
			for k in 6:
				sw_ph[k] = fmod(sw_ph[k] + sw_root * ratios[k] * (1.0 + 0.002 * sin(t * (0.6 + k * 0.17))) * dt, 1.0)
				sw += sin(sw_ph[k] * TAU) * (0.5 / (1.0 + k * 0.5))
			sw *= env * 0.16 * sw_gain
			if sw_age > 22.0:
				sw_age = -1.0
		var dry := lead * lead_amp + pad + rumble * 0.3 + sw
		var wet := echo[echo_i]
		echo[echo_i] = dry + wet * 0.55
		echo_i = (echo_i + 1) % echo.size()
		var o := (dry + wet * 0.6) * 0.8
		buf[i] = Vector2(o, o)
	pb.push_buffer(buf)
