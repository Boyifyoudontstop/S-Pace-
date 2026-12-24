shader_type spatial;
// The green glass. Radio finder: a dot for where the chosen signal lies. Docking: the ring and cross of the nearest port.
render_mode cull_back;
uniform vec2 spot = vec2(0.0);     // -1..1; where the thing is
uniform float behind = 0.0;        // 1: it is behind us (hollow dot)
uniform float strength = 0.0;      // 0 no signal
uniform float docking = 0.0;
uniform float near_ = 0.0;         // docking: 0 far .. 1 touching
uniform float roll = 0.0;
uniform float lit = 1.0;
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	if (r > 1.0) discard;
	float g = 0.0;
	g += 0.22 * smoothstep(0.012, 0.0, abs(r - 0.33)) + 0.22 * smoothstep(0.012, 0.0, abs(r - 0.66));
	g += 0.18 * (smoothstep(0.01, 0.0, abs(p.x)) + smoothstep(0.01, 0.0, abs(p.y)));
	vec2 q = p - spot * 0.86;
	float d = length(q);
	vec3 col = vec3(0.25, 1.0, 0.55);
	if (strength > 0.0) {
		if (docking > 0.5) {
			float R = mix(0.10, 0.45, near_);
			float c = cos(roll), s = sin(roll);
			vec2 u = vec2(q.x * c - q.y * s, q.x * s + q.y * c);
			float cross_ = max(step(abs(u.x), 0.018) * step(abs(u.y), R * 1.3), step(abs(u.y), 0.018) * step(abs(u.x), R));
			float k = max(smoothstep(0.035, 0.015, abs(d - R)), cross_);
			col = mix(col, vec3(1.0, 0.75, 0.3), k);
			g = max(g, k * 1.4);
		} else {
			float beat = 0.5 + 0.5 * sin(TIME * mix(2.0, 9.0, strength));
			float dot_ = behind > 0.5 ? smoothstep(0.03, 0.01, abs(d - 0.08)) : smoothstep(0.09, 0.05, d);
			g = max(g, dot_ * (0.7 + beat));
			g += 0.35 * smoothstep(0.02, 0.0, abs(d - 0.12 - 0.22 * fract(TIME * 0.7))) * strength;
		}
	} else {
		float a = atan(p.x, p.y);
		g += 0.3 * pow(fract((a - TIME * 0.8) / 6.2832), 6.0);
	}
	g *= 0.85 + 0.15 * sin(p.y * 160.0);
	ALBEDO = vec3(0.01, 0.05, 0.035);
	ROUGHNESS = 0.15;
	EMISSION = col * g * 1.3 * lit + vec3(0.0, 0.05, 0.03) * lit;
}
