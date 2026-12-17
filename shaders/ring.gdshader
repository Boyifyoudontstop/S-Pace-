shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded, blend_mix;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/ring.gdshaderinc"
uniform vec3 sun_local = vec3(0.0, 1.0, 0.0);
uniform float planet_r = 120000.0;
uniform float dim = 1.0;
varying vec3 v_obj;
varying vec3 v_view;
void vertex() {
	v_obj = VERTEX;
	vec3 cam_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_view = cam_local - VERTEX;
}
void fragment() {
	float rr = length(v_obj.xz) / planet_r;
	float dens = ring_density(rr);
	vec3 L = normalize(sun_local);
	vec3 V = normalize(v_view);
	float u = (rr - RING_IN) / (RING_OUT - RING_IN);
	// colour: warm cream ice, tan dust, a hint of teal ice in the outer ring
	float n = vnoise(vec3(u * 60.0, 3.0, 1.0));
	vec3 col = mix(vec3(1.0, 0.95, 0.84), vec3(0.86, 0.66, 0.46), n * 0.9);
	col = mix(col, vec3(0.7, 0.85, 0.86), smoothstep(0.55, 0.95, u) * 0.45);
	// shadow of the planet on the rings
	vec3 p = v_obj;
	float b = dot(p, L);
	float c = dot(p, p) - planet_r * planet_r;
	float disc = b * b - c;
	float shadow = 0.0;
	if (disc > 0.0) {
		float t = -b - sqrt(disc);
		float closest = sqrt(max(dot(p, p) - b * b, 0.0));
		shadow = (t > 0.0 || b < 0.0 ? 1.0 : 0.0) * smoothstep(planet_r * 1.03, planet_r * 0.97, closest);
	}
	float sun_side = L.y * V.y > 0.0 ? 1.0 : 0.0;
	float fwd = pow(clamp(-dot(V, L), 0.0, 1.0), 4.0);
	float light = mix(0.28, 1.0, sun_side) + fwd * 1.1 * (1.0 - sun_side);
	light *= 1.0 - shadow * 0.93;
	float fade = smoothstep(200.0, 4000.0, length(VERTEX));
	ALBEDO = col * light * 1.7 * dim;
	ALPHA = clamp(dens * (0.72 + 0.4 * fwd * (1.0 - sun_side)), 0.0, 0.92) * fade * clamp(dim * 1.5, 0.0, 1.0);
}
