shader_type sky;
#include "res://shaders/noise.gdshaderinc"

uniform vec3 sun_dir = vec3(0.55, 0.32, 0.78);
uniform vec3 planet_up = vec3(0.0, 1.0, 0.0);
uniform float atmosphere : hint_range(0.0, 1.0) = 1.0;

float star_layer(vec3 d, float scale, float thresh, float radius, float seed, out vec3 tint) {
	vec3 p = d * scale;
	vec3 id = floor(p);
	vec3 f = fract(p);
	float h = hash13(id + seed);
	vec3 o = 0.2 + 0.6 * vec3(hash13(id + seed + 7.1), hash13(id + seed + 13.7), hash13(id + seed + 21.3));
	float dd = length(f - o);
	tint = mix(vec3(1.0, 0.78, 0.55), vec3(0.65, 0.82, 1.0), hash13(id + seed + 3.3));
	float tw = 0.6 + 0.4 * hash13(id + seed + 5.5);
	return step(thresh, h) * smoothstep(radius, 0.0, dd) * tw;
}

vec3 galaxy(vec3 d, vec3 c, float size, float rot, vec3 tint) {
	if (dot(d, c) < 0.9) return vec3(0.0);
	vec3 u = normalize(cross(c, vec3(0.0, 1.0, 0.001)));
	vec3 v = cross(c, u);
	vec2 p = vec2(dot(d, u), dot(d, v)) / size;
	float cs = cos(rot);
	float sn = sin(rot);
	p = vec2(cs * p.x - sn * p.y, sn * p.x + cs * p.y);
	p.y *= 2.6;
	float r = length(p);
	float a = atan(p.y, p.x);
	float arms = 0.5 + 0.5 * cos(2.0 * a - log(r + 0.001) * 5.0);
	float disk = exp(-r * 2.2) * (0.3 + 0.7 * arms);
	float core = exp(-r * r * 45.0) * 1.6;
	return tint * (disk * 0.9 + core) * smoothstep(1.6, 0.6, r);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sd = normalize(sun_dir);
	float sdot = dot(d, sd);

	// ---- deep space ----
	vec3 space = vec3(0.004, 0.006, 0.016);
	float n1 = fbm(d * 2.2 + 3.0);
	float n2 = fbm(d * 4.5 - 7.0 + n1 * 1.6);
	float neb = smoothstep(0.45, 0.8, n1) * (0.25 + n2 * 1.1);
	float hue = smoothstep(0.3, 0.7, fbm(d * 1.3 + 11.0));
	vec3 nebcol = mix(vec3(0.02, 0.55, 0.6), vec3(0.95, 0.12, 0.3), hue);
	nebcol = mix(nebcol, vec3(1.0, 0.7, 0.35), smoothstep(0.6, 0.9, fbm(d * 3.1 - 2.0)) * 0.6);
	space += nebcol * neb * 0.5;
	// milky band
	vec3 bandn = normalize(vec3(0.3, 0.9, 0.2));
	float bd = dot(d, bandn);
	float band = exp(-bd * bd * 22.0);
	space += vec3(1.0, 0.84, 0.68) * band * (0.05 + 0.5 * fbm(d * 7.0)) * 0.16;
	space *= 1.0 - band * 0.55 * smoothstep(0.55, 0.75, fbm(d * 11.0 + 5.0)); // dust lanes
	// stars
	vec3 t1; vec3 t2; vec3 t3;
	float s1 = star_layer(d, 230.0, 0.965, 0.34, 0.0, t1);
	float s2 = star_layer(d, 90.0, 0.985, 0.38, 10.0, t2);
	float s3 = star_layer(d, 38.0, 0.992, 0.42, 20.0, t3);
	space += t1 * s1 * (1.0 + band * 2.0) + t2 * s2 * 2.2 + t3 * s3 * 5.0;
	// distant galaxies
	space += galaxy(d, normalize(vec3(-0.6, 0.35, -0.7)), 0.05, 0.6, vec3(1.0, 0.85, 0.7)) * 1.4;
	space += galaxy(d, normalize(vec3(0.7, 0.55, 0.45)), 0.035, 2.1, vec3(0.7, 0.85, 1.0)) * 1.2;
	space += galaxy(d, normalize(vec3(-0.2, -0.4, 0.89)), 0.04, 1.2, vec3(1.0, 0.75, 0.85)) * 1.1;

	// ---- daytime atmosphere ----
	float h = dot(d, normalize(planet_up));
	vec3 horizon0 = vec3(0.82, 0.93, 0.86);
	vec3 zenith = vec3(0.06, 0.27, 0.64);
	float sun_h = dot(sd, normalize(planet_up));
	float dusk = smoothstep(0.55, 0.0, sun_h);
	vec3 warm = vec3(1.0, 0.62, 0.38);
	vec3 horizon = mix(horizon0, vec3(1.0, 0.72, 0.5), dusk * 0.85);
	vec3 midsky = mix(vec3(0.42, 0.7, 0.82), vec3(0.5, 0.58, 0.72), dusk * 0.5);
	vec3 day = mix(horizon, midsky, smoothstep(0.0, 0.22, h));
	day = mix(day, zenith, smoothstep(0.12, 0.8, h));
	float sun_near = pow(max(sdot, 0.0), 6.0);
	day = mix(day, warm * 0.9, sun_near * (0.35 + 0.5 * dusk));
	if (h < 0.0) day = mix(day, vec3(0.45, 0.62, 0.62), smoothstep(0.0, -0.3, h));

	float a = smoothstep(0.0, 1.0, atmosphere);
	vec3 col = mix(space, day, a);

	// ---- the sun: disc, 1950s starburst rays, corona ----
	float ang = acos(clamp(sdot, -1.0, 1.0));
	float disc = smoothstep(0.0175, 0.0155, ang);
	vec3 tx = normalize(cross(sd, vec3(0.0, 1.0, 0.0)));
	vec3 ty = cross(sd, tx);
	float az = atan(dot(d, ty), dot(d, tx));
	float rays = pow(0.5 + 0.5 * cos(az * 8.0), 10.0) + 0.5 * pow(0.5 + 0.5 * cos(az * 16.0 + 0.4), 24.0);
	float burst = rays * exp(-ang * 11.0) * 0.55;
	float corona = exp(-ang * 26.0) * 1.4 + exp(-ang * 5.0) * 0.18;
	vec3 suncol = vec3(1.0, 0.93, 0.78);
	col += suncol * (disc * 28.0 + burst + corona) * mix(1.0, 0.65, a);

	COLOR = col;
}
