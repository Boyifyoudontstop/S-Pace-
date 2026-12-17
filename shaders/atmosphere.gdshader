shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;

uniform vec3 sun_dir = vec3(0.55, 0.32, 0.78);
uniform vec3 glow_color : source_color = vec3(0.35, 0.75, 1.0);
uniform float intensity = 1.6;
uniform float power = 1.6;
uniform float visibility = 1.0;
varying vec3 w_normal;
void vertex() { w_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float a = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float g = pow(a, power);
	float lit = clamp(-dot(w_normal, normalize(sun_dir)) * 0.0 + 0.55 + 0.6 * dot(-w_normal, -normalize(sun_dir)), 0.12, 1.0);
	ALBEDO = glow_color * g * lit * intensity * visibility;
	ALPHA = 1.0;
}
