shader_type spatial;
render_mode unshaded;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/ring.gdshaderinc"
uniform vec3 sun_local = vec3(0.0, 1.0, 0.0);
uniform float planet_r = 120000.0;
uniform float dim = 1.0;
varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }
void fragment() {
	vec3 d = normalize(v_obj);
	float ca = cos(TIME * 0.004);
	float sa = sin(TIME * 0.004);
	vec3 dd = vec3(ca * d.x - sa * d.z, d.y, sa * d.x + ca * d.z);
	float y = dd.y;
	float warp = fbm(vec3(dd.x * 3.0, y * 9.0, dd.z * 3.0)) * 0.22 + 0.06 * fbm(dd * 16.0);
	float b = y * 13.0 + warp * 13.0;
	float band = 0.5 + 0.5 * sin(b);
	float band2 = 0.5 + 0.5 * sin(b * 2.3 + 1.3);
	vec3 cream = vec3(0.95, 0.88, 0.72);
	vec3 ochre = vec3(0.84, 0.6, 0.32);
	vec3 cherry = vec3(0.72, 0.22, 0.18);
	vec3 teal = vec3(0.32, 0.62, 0.64);
	vec3 col = mix(cream, ochre, band);
	col = mix(col, cherry, smoothstep(0.72, 1.0, band2) * 0.65);
	col = mix(col, teal, smoothstep(0.7, 0.95, fbm(dd * 4.0 + 8.0)) * smoothstep(0.1, 0.5, abs(y)) * 0.45);
	vec2 sp = vec2(atan(dd.z, dd.x), y);
	vec2 dl = (sp - vec2(1.1, -0.28)) / vec2(0.36, 0.12);
	float spot = smoothstep(1.0, 0.35, length(dl));
	float swirl = 0.5 + 0.5 * sin(atan(dl.y, dl.x) * 3.0 + length(dl) * 9.0);
	col = mix(col, mix(cherry, vec3(0.97, 0.9, 0.78), swirl * 0.6), spot * 0.85);
	col *= 0.9 + 0.2 * fbm(dd * 40.0);

	vec3 L = normalize(sun_local);
	float ndl = dot(d, L);
	// ring shadow on the planet: march from this point toward the sun and see if we cross the ring plane
	float rs = 0.0;
	if (ndl > -0.2 && abs(L.y) > 0.001) {
		vec3 p = v_obj;
		float t = -p.y / L.y;
		if (t > 0.0) {
			vec3 h = p + L * t;
			float rr = length(h.xz) / planet_r;
			rs = ring_density(rr);
		}
	}
	float lit = smoothstep(-0.2, 0.75, ndl);
	lit = pow(lit, 0.85);
	lit *= 1.0 - rs * 0.88;
	vec3 term = mix(vec3(1.0, 0.42, 0.28), vec3(1.0), smoothstep(0.0, 0.35, ndl));   // rosy terminator
	vec3 rgb = col * term * lit * 1.5 + col * vec3(0.5, 0.6, 0.9) * 0.015;
	// atmospheric rim scattering
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	rgb += vec3(1.0, 0.72, 0.42) * fres * smoothstep(-0.3, 0.5, ndl) * 1.1;
	ALBEDO = rgb * dim;
}
