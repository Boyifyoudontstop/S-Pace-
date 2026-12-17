shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
#include "res://shaders/noise.gdshaderinc"
varying float rad;
void vertex() { rad = UV.x; }
void fragment() {
	float r = rad;
	float n = vnoise(vec3(r * 70.0, 1.0, 2.0));
	float n2 = vnoise(vec3(r * 260.0, 5.0, 9.0));
	float dens = 0.45 + 0.35 * sin(r * 130.0 + sin(r * 29.0) * 2.5) + 0.3 * (n - 0.5) + 0.15 * (n2 - 0.5);
	float gap = 1.0 - smoothstep(0.035, 0.0, abs(r - 0.62)) * 0.95;
	gap *= 1.0 - smoothstep(0.012, 0.0, abs(r - 0.84)) * 0.9;
	float edge = smoothstep(0.0, 0.06, r) * smoothstep(1.0, 0.94, r);
	vec3 col = mix(vec3(0.93, 0.85, 0.7), vec3(0.75, 0.55, 0.4), n);
	col = mix(col, vec3(0.5, 0.62, 0.6), smoothstep(0.7, 0.95, r) * 0.4);
	float fade = smoothstep(30.0, 600.0, length(VERTEX));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = clamp(dens, 0.0, 1.0) * gap * edge * 0.92 * fade;
}
