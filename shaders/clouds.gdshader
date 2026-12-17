shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;
#include "res://shaders/noise.gdshaderinc"
uniform float drift = 0.0;
uniform vec3 sun_dir = vec3(0.55, 0.32, 0.78);
varying vec3 v_obj;
varying vec3 w_normal;
void vertex() {
	v_obj = VERTEX;
	w_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 d = normalize(v_obj).zxy;
	vec3 q = d * 7.0 + vec3(drift);
	float c = fbm(q) + 0.45 * fbm(q * 3.5 + 4.0) + 0.15 * fbm(q * 14.0);
	float a = smoothstep(0.86, 1.16, c);
	float fade = smoothstep(250.0, 2500.0, length(VERTEX));
	float lit = clamp(dot(w_normal, normalize(sun_dir)) * 0.7 + 0.45, 0.06, 1.0);
	vec3 shade = mix(vec3(0.55, 0.62, 0.78), vec3(1.0, 0.97, 0.9), clamp(lit * 1.1, 0.0, 1.0));
	ALBEDO = shade * lit;
	ALPHA = a * fade * 0.92;
}
