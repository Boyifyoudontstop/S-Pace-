shader_type spatial;
// Launch-country ground: apron concrete, dusty desert, banded red mesas, sparse scrub.
#include "res://shaders/noise.gdshaderinc"
varying vec3 v_pos;
varying vec3 v_nrm;
void vertex() { v_pos = VERTEX; v_nrm = NORMAL; }
void fragment() {
	vec2 p = v_pos.xz;
	float r = length(p);
	float h = v_pos.y + r * r / 120000.0;     // height above the local sphere surface
	float slope = 1.0 - clamp(v_nrm.y, 0.0, 1.0);
	// desert base: two-scale dust and ripples
	float n1 = vnoise(vec3(p * 0.004, 1.0));
	float n2 = vnoise(vec3(p * 0.05, 3.0));
	float n3 = vnoise(vec3(p * 0.9, 5.0));
	float n4 = vnoise(vec3(p * 6.0, 7.0));
	vec3 sand = mix(vec3(0.72, 0.55, 0.36), vec3(0.86, 0.7, 0.48), n1);
	sand *= 0.8 + 0.28 * n2 + 0.14 * (n3 - 0.5) + 0.08 * (n4 - 0.5);
	// dry cracked patches
	float crack = smoothstep(0.55, 0.62, vnoise(vec3(p * 0.012, 9.0)));
	sand = mix(sand, vec3(0.8, 0.7, 0.58) * (0.92 + 0.1 * n3), crack * 0.5);
	// sparse scrub: olive-grey tufts, mostly in low spots
	float tuft = smoothstep(0.76, 0.82, vnoise(vec3(p * 0.35, 11.0))) * smoothstep(0.35, 0.65, vnoise(vec3(p * 0.01, 12.0)));
	sand = mix(sand, vec3(0.32, 0.36, 0.2) * (0.8 + 0.4 * n4), tuft * 0.8);
	// mesa strata
	float strat = 0.5 + 0.5 * sin(h * 0.55 + vnoise(vec3(p * 0.02, 13.0)) * 5.0);
	vec3 rock = mix(vec3(0.62, 0.27, 0.17), vec3(0.85, 0.5, 0.3), strat);
	rock = mix(rock, vec3(0.5, 0.33, 0.28), smoothstep(0.35, 0.8, vnoise(vec3(p * 0.04, h * 0.2))) * 0.5);
	float cliff = smoothstep(0.06, 0.35, slope) + smoothstep(8.0, 60.0, h) * 0.5;
	vec3 col = mix(sand, rock, clamp(cliff, 0.0, 1.0));
	// mesa tops: pale dusty cap
	col = mix(col, vec3(0.8, 0.65, 0.45) * (0.9 + 0.2 * n2), smoothstep(0.03, 0.0, slope) * smoothstep(25.0, 70.0, h) * 0.6);
	// concrete apron with expansion joints
	float apron = smoothstep(95.0, 78.0, r);
	vec2 g = abs(fract(p / 12.0) - 0.5);
	float joint = smoothstep(0.47, 0.5, max(g.x, g.y));
	vec3 conc = vec3(0.78, 0.74, 0.66) * (0.92 + 0.08 * n3) * (1.0 - joint * 0.18);
	col = mix(col, conc, apron);
	// oil-stain / scorch around the pad
	col *= 1.0 - smoothstep(110.0, 40.0, r) * smoothstep(0.4, 0.7, n2) * 0.25;
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.75, apron);
	SPECULAR = 0.15;
}
