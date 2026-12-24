extends Node3D
## The sky between stops, and behind the first and last pages: stars, the Sun, the world you leave and the one ahead.
## It wraps itself round whichever camera is current, so it needs no place in the world.
const SKY := "
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
uniform vec3 sun_dir = vec3(0.0, 0.3, -1.0);
uniform float sun = 0.02;
varying vec3 d;
float h1(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
vec3 h3(vec3 p) { return vec3(h1(p), h1(p + 17.3), h1(p + 41.7)); }
float vn(vec3 p) { vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1,0,0)), f.x), mix(h1(i + vec3(0,1,0)), h1(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h1(i + vec3(0,0,1)), h1(i + vec3(1,0,1)), f.x), mix(h1(i + vec3(0,1,1)), h1(i + vec3(1,1,1)), f.x), f.y), f.z); }
void vertex() { d = normalize(VERTEX); }
vec3 stars(vec3 v, float scale, float dens, float size) {
	vec3 p = v * scale; vec3 c = floor(p); vec3 r = h3(c);
	if (r.x > dens) { return vec3(0.0); }
	vec3 q = normalize(c + 0.25 + 0.5 * h3(c + 7.7));
	float a = length(cross(v, q)) * scale;
	float b = pow(r.y, 5.0) * 2.4 + 0.12;
	return mix(vec3(1.0, 0.82, 0.62), vec3(0.72, 0.85, 1.0), r.z) * b * smoothstep(size, 0.0, a);
}
void fragment() {
	vec3 v = normalize(d);
	float band = exp(-pow(dot(v, normalize(vec3(0.35, 0.86, 0.37))) * 3.6, 2.0));
	float cloud = vn(v * 5.0) * 0.6 + vn(v * 13.0) * 0.3 + vn(v * 31.0) * 0.1;
	vec3 c = vec3(0.0012, 0.0018, 0.0045) + band * pow(cloud, 2.6) * vec3(0.040, 0.042, 0.056);
	c += stars(v, 70.0, 0.05, 0.09) * 1.6 + stars(v, 160.0, 0.05 + band * 0.12, 0.14) * 0.8;
	float s = acos(clamp(dot(v, normalize(sun_dir)), -1.0, 1.0));
	float r = 0.0022 + 0.03 * sun;
	c += vec3(1.0, 0.95, 0.84) * (6.0 * smoothstep(r, r * 0.7, s) + (0.25 + 0.7 * sun) * exp(-s / (0.012 + 0.09 * sun)) + 0.035 * sun * exp(-s * 2.6));
	ALBEDO = c;
}"
const BALL := "
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 sun_dir = vec3(1.0, 0.3, 0.3);
uniform vec3 a : source_color; uniform vec3 b : source_color; uniform vec3 rim : source_color;
uniform float kind = 0.0; uniform float bands = 10.0; uniform float turn = 0.0; uniform float light = 1.0; uniform float spot = 0.0;
varying vec3 p; varying vec3 wn; varying vec3 wv;
float h1(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec3 q) { vec3 i = floor(q); vec3 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1,0,0)), f.x), mix(h1(i + vec3(0,1,0)), h1(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h1(i + vec3(0,0,1)), h1(i + vec3(1,0,1)), f.x), mix(h1(i + vec3(0,1,1)), h1(i + vec3(1,1,1)), f.x), f.y), f.z); }
float fbm(vec3 q) { float s = 0.0; float k = 0.5; for (int i = 0; i < 6; i++) { s += vn(q) * k; q = q * 2.03 + 11.7; k *= 0.5; } return s; }
void vertex() { p = normalize(VERTEX); wn = normalize(mat3(MODEL_MATRIX) * NORMAL); wv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float ct = cos(turn); float st = sin(turn);
	vec3 q = vec3(p.x * ct + p.z * st, p.y, p.z * ct - p.x * st);
	vec3 n = normalize(wn); vec3 view = normalize(CAMERA_POSITION_WORLD - wv);
	float l = dot(n, normalize(sun_dir));
	float day = smoothstep(-0.08, 0.35, l) * (0.35 + 0.65 * clamp(l, 0.0, 1.0));
	vec3 c; vec3 night = vec3(0.0); float cl = 0.0;
	if (kind < 0.5) {
		float w = fbm(vec3(q.x * 2.0, q.y * 7.0, q.z * 2.0)) - 0.5;
		vec2 o = vec2(atan(q.x, q.z) - 0.55, (q.y + 0.36) * 1.9);
		float e = spot * exp(-dot(o, o) * 26.0);
		float y = q.y + w * 0.10 + (fbm(q * vec3(9.0, 22.0, 9.0)) - 0.5) * 0.05 + e * 0.12 * sign(o.y);
		float t = vn(vec3(3.7, y * bands * 0.55, 1.3)) * 0.62 + vn(vec3(9.1, y * bands * 1.7, 5.3)) * 0.38;
		t = mix(t, fbm(vec3(q.x * 4.0 + w * 3.0, y * bands * 2.0, q.z * 4.0)), 0.30);
		c = mix(a, b, smoothstep(0.28, 0.68, t));
		c = mix(c, vec3(0.62, 0.17, 0.08), smoothstep(0.35, 0.75, e));
	} else if (kind < 1.5) {
		float f = fbm(q * 3.0); float g = fbm(q * 9.0 + 4.0);
		c = mix(a, b, smoothstep(0.3, 0.68, f)) * (0.6 + 0.8 * g);
		c = mix(c, vec3(0.9, 0.92, 0.95), smoothstep(0.90, 0.95, abs(q.y) + (g - 0.5) * 0.12) * step(0.5, bands));
	} else {
		float f = fbm(q * 1.9 + 3.1) + 0.12 * (fbm(q * 9.0) - 0.5);
		float land = smoothstep(0.515, 0.535, f);
		vec3 sea = mix(vec3(0.010, 0.055, 0.17), vec3(0.03, 0.18, 0.30), smoothstep(0.40, 0.53, f));
		vec3 soil = mix(vec3(0.10, 0.17, 0.05), vec3(0.42, 0.32, 0.17), smoothstep(0.35, 0.65, fbm(q * 5.0 + 9.0)));
		c = mix(sea, soil, land);
		c = mix(c, vec3(0.85, 0.9, 0.95), smoothstep(0.80, 0.88, abs(q.y) + (f - 0.5) * 0.4));
		vec3 cq = q * 2.6 + vec3(fbm(q * 3.0) * 1.7, 0.0, 0.0); cq.y *= 1.7;
		cl = smoothstep(0.47, 0.70, fbm(cq + 21.0));
		c = mix(c, vec3(0.92, 0.94, 0.96), cl * 0.92);
		vec3 hv = normalize(normalize(sun_dir) + view);
		c += vec3(1.0, 0.85, 0.6) * pow(max(dot(n, hv), 0.0), 60.0) * 0.5 * (1.0 - land) * (1.0 - cl);
		night = vec3(1.0, 0.65, 0.28) * smoothstep(0.62, 0.8, vn(q * 150.0) * (0.50 + fbm(q * 9.0) * 0.75)) * land * (1.0 - cl) * smoothstep(0.03, -0.12, l);
	}
	float f = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 3.0);
	c = c * day + rim * f * smoothstep(-0.25, 0.4, l) * 0.9;
	ALBEDO = c * light + night * 0.9;
}"
const RING := "
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, fog_disabled, shadows_disabled;
uniform vec3 a : source_color; uniform float light = 1.0;
varying vec2 u;
float h(float x) { return fract(sin(x * 91.7) * 4375.3); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h(i), h(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() { u = UV * 2.0 - 1.0; }
void fragment() {
	float r = length(u);
	float in_ = smoothstep(0.55, 0.57, r) * smoothstep(1.0, 0.985, r);
	float k = 0.35 + 0.4 * n1(r * 38.0) + 0.3 * n1(r * 130.0);
	k *= 1.0 - 0.9 * smoothstep(0.835, 0.84, r) * smoothstep(0.865, 0.86, r);
	ALBEDO = a * light * (0.6 + 0.4 * n1(r * 60.0));
	ALPHA = clamp(in_ * k, 0.0, 1.0);
}"
## kind 0 banded, 1 rock, 2 the one with weather
const LOOKS := {
	"triton": {"kind": 0, "a": Color(0.10, 0.22, 0.62), "b": Color(0.24, 0.45, 0.86), "rim": Color(0.35, 0.6, 1.0), "bands": 7.0},
	"miranda": {"kind": 0, "a": Color(0.50, 0.80, 0.82), "b": Color(0.62, 0.88, 0.88), "rim": Color(0.7, 1.0, 1.0), "bands": 4.0},
	"saturn": {"kind": 0, "a": Color(0.70, 0.56, 0.36), "b": Color(0.93, 0.83, 0.62), "rim": Color(1.0, 0.9, 0.7), "bands": 16.0, "ring": Color(0.86, 0.77, 0.62)},
	"jupiter": {"kind": 0, "a": Color(0.58, 0.34, 0.20), "b": Color(0.94, 0.85, 0.72), "rim": Color(1.0, 0.85, 0.7), "bands": 21.0},
	"ceres": {"kind": 1, "a": Color(0.20, 0.19, 0.18), "b": Color(0.45, 0.42, 0.38), "rim": Color(0.05, 0.05, 0.05), "bands": 0.0},
	"mars": {"kind": 1, "a": Color(0.36, 0.14, 0.07), "b": Color(0.80, 0.40, 0.20), "rim": Color(0.8, 0.45, 0.3), "bands": 1.0},
	"earth": {"kind": 2, "a": Color.WHITE, "b": Color.WHITE, "rim": Color(0.35, 0.62, 1.0), "bands": 0.0},
}
const SKY_R := 1500.0
const BALL_D := 1100.0

var _sky: MeshInstance3D
var _sky_m: ShaderMaterial
var _balls := {}                 ## id -> {node, mat, ring_mat}
var _shaders := {}
var _light: DirectionalLight3D
var _heading := Basis.IDENTITY   ## which way "ahead" is
var _turn := 0.0

func _ready() -> void:
	var codes := {"sky": SKY, "ball": BALL, "ring": RING}
	for k in codes:
		var sh := Shader.new()
		sh.code = codes[k]
		_shaders[k] = sh
	_sky = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = SKY_R
	m.height = SKY_R * 2.0
	_sky.mesh = m
	_sky_m = ShaderMaterial.new()
	_sky_m.shader = _shaders["sky"]
	_sky.material_override = _sky_m
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sky)
	_light = DirectionalLight3D.new()
	_light.light_color = Color(1.0, 0.95, 0.86)
	add_child(_light)
	visible = false

func _ball(id: String) -> Dictionary:
	if _balls.has(id):
		return _balls[id]
	var look: Dictionary = LOOKS[id]
	var n := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 96
	m.rings = 48
	n.mesh = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _shaders["ball"]
	for k in ["a", "b", "rim", "bands"]:
		mat.set_shader_parameter(k, look[k])
	mat.set_shader_parameter("kind", float(look["kind"]))
	mat.set_shader_parameter("spot", 1.0 if id == "jupiter" else 0.0)
	n.material_override = mat
	add_child(n)
	var d := {"node": n, "mat": mat, "ring": null}
	if look.has("ring"):
		var r := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(4.6, 4.6)
		r.mesh = pm
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rm := ShaderMaterial.new()
		rm.shader = _shaders["ring"]
		rm.set_shader_parameter("a", look["ring"])
		r.material_override = rm
		n.add_child(r)
		d["ring"] = rm
	_balls[id] = d
	return d

## Point "ahead" where the crew is looking now (level, so the horizon stays honest).
func face(b: Basis) -> void:
	var f := -b.z
	f.y = 0.0
	_heading = Basis.looking_at(f.normalized()) if f.length() > 0.05 else Basis.IDENTITY

func _put(id: String, yaw: float, pitch: float, ang: float, sun_dir: Vector3, light: float) -> void:
	var d := _ball(id)
	var n: MeshInstance3D = d["node"]
	var dir := _heading * (Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Vector3.FORWARD)
	n.position = dir * BALL_D
	n.basis = (_heading * Basis(Vector3(0, 0, 1), 0.35) * Basis(Vector3.RIGHT, 0.3)).scaled(Vector3.ONE * BALL_D * sin(deg_to_rad(ang)))
	n.visible = ang > 0.03
	d["mat"].set_shader_parameter("sun_dir", sun_dir)
	d["mat"].set_shader_parameter("light", light)
	d["mat"].set_shader_parameter("turn", _turn)
	if d["ring"] != null:
		d["ring"].set_shader_parameter("light", light * 0.9)

func _only(ids: Array) -> void:
	for id in _balls:
		if not id in ids:
			_balls[id]["node"].visible = false

func _sun(dir: Vector3, sun: float) -> void:
	_sky_m.set_shader_parameter("sun_dir", dir)
	_sky_m.set_shader_parameter("sun", sun)
	_light.light_energy = 0.25 + 1.6 * sqrt(sun)
	_light.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)

## p 0..1 along the leg: the old world shrinks on the left, the new one grows on the right, the Sun warms up between.
func show_leg(from: String, to: String, p: float, sun: float) -> void:
	visible = true
	var dir := (_heading * Vector3(0.05, 0.30, -1.0)).normalized()
	_sun(dir, sun)
	_put(from, 24.0, -2.0, 21.0 / (1.0 + 70.0 * p * p), (_heading * Vector3(0.75, 0.35, 0.45)).normalized(), 0.75 + 0.5 * sun)
	_put(to, -23.0, -3.0, 19.0 / (1.0 + 70.0 * (1.0 - p) * (1.0 - p)), (_heading * Vector3(-0.75, 0.35, 0.45)).normalized(), 0.75 + 0.5 * sun)
	_only([from, to])

## One world, large, for the front page, the arrival and the ending.
func show_world(id: String, yaw: float, pitch: float, ang: float, sun: float, light_from := Vector3(-0.75, 0.35, 0.3)) -> void:
	visible = true
	_sun((_heading * Vector3(-0.62, 0.38, -0.7)).normalized(), sun)
	_put(id, yaw, pitch, ang, (_heading * light_from).normalized(), 0.85 + 0.4 * sun)
	_only([id])

func follow(cam: Camera3D, delta: float) -> void:
	_turn += delta * 0.012
	if cam == null:
		return
	global_position = cam.global_position
	scale = Vector3.ONE * minf(1.0, cam.far * 0.92 / SKY_R)
