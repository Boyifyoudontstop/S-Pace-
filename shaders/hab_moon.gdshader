shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
// Close-orbit moon: multi-scale craters and maria, perturbed normals. Object radius ~4000 m.
varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }
float height(vec3 p) {
	float h = fbm(p * 0.0011) * 0.9;
	h += fbm(p * 0.006) * 0.35;
	float cr = 1.0 - abs(fbm(p * 0.0035) * 2.0 - 1.0);
	h -= smoothstep(0.78, 0.95, cr) * 0.35;
	float cr2 = 1.0 - abs(fbm(p * 0.012 + 5.0) * 2.0 - 1.0);
	h -= smoothstep(0.82, 0.96, cr2) * 0.12;
	h += vnoise(p * 0.05) * 0.04;
	return h;
}
void fragment() {
	vec3 p = v_obj;
	float e = 6.0;
	float h0 = height(p);
	vec3 g = vec3(height(p + vec3(e, 0, 0)) - h0, height(p + vec3(0, e, 0)) - h0, height(p + vec3(0, 0, e)) - h0) / e;
	vec3 nobj = normalize(p);
	g -= nobj * dot(g, nobj);
	vec3 nn = normalize(nobj - g * 140.0);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
	float mare = smoothstep(0.35, 0.55, fbm(p * 0.0007 + 9.0));
	vec3 hi = vec3(0.74, 0.70, 0.64);
	vec3 lo = vec3(0.30, 0.29, 0.30);
	vec3 c = mix(hi, lo, mare * 0.8);
	c *= 0.75 + 0.5 * smoothstep(-0.2, 0.7, h0);
	ALBEDO = c;
	ROUGHNESS = 0.92;
}
