shader_type spatial;
// The capsule's skins. Round holes are cut here, so the curve of the bell stays exact.
render_mode cull_back;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // above
uniform sampler2D tex_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // below
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float split = -0.62;       // height where b turns into a
uniform vec3 stripe : source_color = vec3(0.72, 0.09, 0.12);
uniform float stripe_h = 0.045;
uniform vec4 holes[3];             // direction x, direction z, height, radius
uniform float frost : hint_range(0, 1) = 0.3;
uniform float wear : hint_range(0, 1) = 0.4;
uniform float quilted = 0.0;
uniform float metal = 0.25;
uniform float rough = 0.42;
varying vec3 lp;

void vertex() { lp = VERTEX; }

void fragment() {
	for (int i = 0; i < 3; i++) {
		vec3 d = vec3(holes[i].x, 0.0, holes[i].y);
		vec3 q = lp - vec3(0.0, holes[i].z, 0.0);
		float a = dot(q, d);
		if (a > 0.0 && length(q - d * a) < holes[i].w) discard;
	}
	float n = texture(noise, UV * 0.23).r;
	float n2 = texture(noise, UV * 1.7).r;
	vec3 c = mix(texture(tex_b, UV).rgb, texture(tex_a, UV).rgb, step(split, lp.y));
	float s = step(abs(lp.y - split), stripe_h);
	c = mix(c, stripe, s);
	float r = rough;
	float m = metal;
	vec3 nm = texture(tex_n, UV).rgb;
	if (quilted > 0.5) {
		vec2 g = vec2(UV.x * 3.0 + UV.y * 3.0, UV.x * 3.0 - UV.y * 3.0);
		vec2 f = abs(fract(g) - 0.5) * 2.0;
		float puff = (1.0 - pow(f.x, 6.0)) * (1.0 - pow(f.y, 6.0));
		c = mix(vec3(0.10, 0.05, 0.03), mix(vec3(0.34, 0.15, 0.07), vec3(0.42, 0.22, 0.10), n2), puff);
		vec2 e = (fract(g) - 0.5) * 0.9;
		nm = vec3(0.5 + (e.x + e.y) * 0.45, 0.5 + (e.x - e.y) * 0.45, 0.85);
		r = 0.75;
		m = 0.15;
	}
	// years of small stones: bare metal where the paint has gone
	float chip = smoothstep(0.70, 0.73, n * 0.65 + n2 * 0.35 + wear * 0.16) * (1.0 - quilted);
	c = mix(c, vec3(0.30, 0.31, 0.32), chip * 0.85);
	m = mix(m, 0.8, chip);
	c *= mix(1.0, 0.55 + 0.6 * n, 0.35 + 0.4 * wear);
	// frost gathers low, in the hollows, and in patches
	float f = smoothstep(1.0 - frost, 1.25 - frost, n * 0.6 + n2 * 0.35 + 0.18 * smoothstep(0.3, -1.2, lp.y));
	c = mix(c, vec3(0.70, 0.82, 0.92), f * 0.8);
	r = mix(r, 0.85 - 0.45 * n2, f);
	m = mix(m, 0.0, f);
	ALBEDO = c;
	METALLIC = m;
	ROUGHNESS = r;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = quilted > 0.5 ? 1.6 : 0.8;
}
