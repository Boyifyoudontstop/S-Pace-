shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }
void fragment() {
	vec3 d = normalize(v_obj);
	float y = d.y;
	float warp = fbm(vec3(d.x * 3.0, y * 9.0, d.z * 3.0)) * 0.22 + 0.06 * fbm(d * 16.0);
	float b = y * 13.0 + warp * 13.0;
	float band = 0.5 + 0.5 * sin(b);
	float band2 = 0.5 + 0.5 * sin(b * 2.3 + 1.3);
	vec3 cream = vec3(0.95, 0.88, 0.72);
	vec3 ochre = vec3(0.84, 0.6, 0.32);
	vec3 cherry = vec3(0.72, 0.22, 0.18);
	vec3 teal = vec3(0.32, 0.62, 0.64);
	vec3 col = mix(cream, ochre, band);
	col = mix(col, cherry, smoothstep(0.72, 1.0, band2) * 0.65);
	col = mix(col, teal, smoothstep(0.7, 0.95, fbm(d * 4.0 + 8.0)) * smoothstep(0.1, 0.5, abs(y)) * 0.45);
	// great storm
	vec2 sp = vec2(atan(d.z, d.x), y);
	vec2 dl = (sp - vec2(1.1, -0.28)) / vec2(0.36, 0.12);
	float spot = smoothstep(1.0, 0.35, length(dl));
	float swirl = 0.5 + 0.5 * sin(atan(dl.y, dl.x) * 3.0 + length(dl) * 9.0);
	col = mix(col, mix(cherry, vec3(0.97, 0.9, 0.78), swirl * 0.6), spot * 0.85);
	col *= 0.9 + 0.2 * fbm(d * 40.0);
	ALBEDO = col;
	ROUGHNESS = 0.75;
	EMISSION = col * 0.03;
}
