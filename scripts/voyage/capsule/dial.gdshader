shader_type spatial;
// One round instrument on one quad: radium marks, a coloured band, a needle, a jewel of light behind it.
render_mode cull_back;
uniform float value : hint_range(0, 1) = 0.0;
uniform float lit = 1.0;           // the bulb behind the face
uniform float cracked = 0.0;
uniform vec2 low_band = vec2(0.0, 0.15);
uniform vec2 high_band = vec2(1.0, 1.0);
uniform vec3 low_col : source_color = vec3(0.9, 0.12, 0.10);
uniform vec3 high_col : source_color = vec3(0.9, 0.12, 0.10);
uniform float marks = 10.0;

float line(vec2 p, vec2 a, vec2 b, float w) {
	vec2 d = b - a;
	float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	return smoothstep(w + 0.012, w, length(p - a - d * t));
}
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	if (r > 1.0) discard;
	float sweep = 4.19;                       // 240 degrees
	float a = atan(p.x, p.y);                 // 0 is up, clockwise
	float t = a / sweep + 0.5;
	vec3 face = mix(vec3(0.86, 0.80, 0.64), vec3(0.62, 0.55, 0.40), smoothstep(0.5, 1.0, r));
	float ink = 0.0;
	if (t > -0.01 && t < 1.01) {
		float g = abs(fract(t * marks + 0.5) - 0.5) / marks * sweep * r;
		ink = smoothstep(0.022, 0.012, g) * step(0.66, r) * step(r, 0.90);
		float g2 = abs(fract(t * marks * 4.0 + 0.5) - 0.5) / (marks * 4.0) * sweep * r;
		ink = max(ink, smoothstep(0.014, 0.006, g2) * step(0.80, r) * step(r, 0.90));
		if (r > 0.52 && r < 0.61) {
			if (t >= low_band.x && t <= low_band.y) face = low_col;
			if (t >= high_band.x && t <= high_band.y) face = high_col;
		}
	}
	float na = (clamp(value, 0.0, 1.0) - 0.5) * sweep;
	vec2 nd = vec2(sin(na), cos(na));
	float shade = line(p - vec2(0.03, -0.04), -nd * 0.2, nd * 0.78, 0.03);
	float needle = line(p, -nd * 0.2, nd * 0.80, 0.026);
	float hub = smoothstep(0.13, 0.11, r);
	vec3 c = mix(face, vec3(0.05, 0.10, 0.11), ink);
	c = mix(c, c * 0.45, shade * 0.7);
	c = mix(c, vec3(0.78, 0.07, 0.08), needle);
	c = mix(c, vec3(0.12, 0.07, 0.05), hub);
	float crack = 0.0;
	if (cracked > 0.5) {
		vec2 o = vec2(0.18, 0.22);
		crack = max(line(p, o, vec2(-0.9, 0.55), 0.008), max(line(p, o, vec2(0.75, 0.75), 0.008), max(line(p, o, vec2(0.45, -0.95), 0.008), line(p, vec2(0.28, -0.2), vec2(0.95, -0.3), 0.006))));
	}
	ALBEDO = mix(c, vec3(0.95), crack);
	ROUGHNESS = 0.35;
	// the bulb, and the radium that glows even with the power off
	EMISSION = c * vec3(1.0, 0.72, 0.38) * lit * (0.75 - 0.35 * r) + vec3(0.25, 0.95, 0.55) * max(ink, needle) * mix(0.30, 0.0, clamp(lit, 0.0, 1.0));
}
