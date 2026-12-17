shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }

void fragment() {
	vec3 o = normalize(v_obj);
	vec3 d = o.zxy; // pole of the noise frame is away from the launch pad
	float cont = fbm(d * 2.6 + 4.0) + 0.25 * fbm(d * 9.0);
	float padmask = smoothstep(0.9990, 0.9998, o.y);
	float land = max(smoothstep(0.58, 0.63, cont), padmask);
	float mid = fbm(d * 60.0);
	float fine = fbm(d * 900.0);
	vec3 ocean = mix(vec3(0.02, 0.22, 0.34), vec3(0.1, 0.58, 0.64), smoothstep(0.3, 0.58, cont));
	vec3 sand = vec3(0.9, 0.8, 0.6);
	vec3 grass = vec3(0.42, 0.6, 0.38);
	vec3 rust = vec3(0.74, 0.3, 0.2);
	vec3 landc = mix(sand, grass, smoothstep(0.3, 0.7, mid));
	landc = mix(landc, rust, smoothstep(0.62, 0.8, fbm(d * 5.0 + 9.0)) * 0.7);
	landc *= 0.82 + 0.36 * fine;
	landc = mix(landc, vec3(0.86, 0.82, 0.7) * (0.9 + 0.15 * fine), padmask);
	vec3 col = mix(ocean, landc, land);
	float ice = smoothstep(0.86, 0.93, abs(o.x) + (mid - 0.5) * 0.08);
	col = mix(col, vec3(0.95, 0.97, 0.98), ice);
	ALBEDO = col;
	ROUGHNESS = mix(0.22, 0.92, land) * (1.0 - ice * 0.3);
	SPECULAR = mix(0.7, 0.2, land);
}
