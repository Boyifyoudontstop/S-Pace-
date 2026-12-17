shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }
void fragment() {
	vec3 d = normalize(v_obj);
	float n = fbm(d * 6.0);
	float ridge = 1.0 - abs(fbm(d * 14.0) * 2.0 - 1.0);
	float cr = smoothstep(0.7, 0.95, ridge);
	vec3 c = mix(vec3(0.62, 0.58, 0.55), vec3(0.88, 0.8, 0.7), n);
	c *= 1.0 - 0.35 * cr;
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
