shader_type spatial;
// Analytic single-scattering atmosphere drawn on a shell: thin glowing limb, sunset terminator,
// haze over the planet disc. Works for any planet (uniforms).
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled;

uniform vec3 sun_dir = vec3(0.55, 0.32, 0.78);   // world, toward sun
uniform float planet_r = 60000.0;
uniform float atmo_r = 74000.0;
uniform float scale_h = 3200.0;
uniform vec3 color_day : source_color = vec3(0.22, 0.5, 1.0);
uniform vec3 color_dusk : source_color = vec3(1.0, 0.45, 0.2);
uniform float intensity = 1.0;
uniform float visibility = 1.0;

void fragment() {
	vec3 ro_w = INV_VIEW_MATRIX[3].xyz;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 ro = ro_w - center;
	vec3 rd = normalize(mat3(INV_VIEW_MATRIX) * normalize(VERTEX));
	vec3 L = normalize(sun_dir);
	float b = dot(ro, rd);
	float c = dot(ro, ro) - atmo_r * atmo_r;
	float disc = b * b - c;
	if (disc <= 0.0) { ALBEDO = vec3(0.0); ALPHA = 1.0; }
	else {
		float sq = sqrt(disc);
		float t0 = max(-b - sq, 0.0);
		float t1 = -b + sq;
		float cp = dot(ro, ro) - planet_r * planet_r;
		float dp = b * b - cp;
		if (dp > 0.0) {
			float tp = -b - sqrt(dp);
			if (tp > 0.0) t1 = min(t1, tp);
		}
		const int N = 14;
		float dt = max(t1 - t0, 0.0) / float(N);
		vec3 acc = vec3(0.0);
		float od = 0.0;
		for (int i = 0; i < N; i++) {
			vec3 p = ro + rd * (t0 + (float(i) + 0.5) * dt);
			float h = max(length(p) - planet_r, 0.0);
			float dens = exp(-h / scale_h);
			vec3 up = normalize(p);
			float mu = dot(up, L);
			float sunvis = smoothstep(-0.15, 0.3, mu);
			vec3 tint = mix(color_dusk, color_day, smoothstep(0.0, 0.5, mu));
			tint = mix(tint, color_dusk * vec3(1.0, 1.15, 1.3), pow(max(dot(rd, L), 0.0), 8.0) * 0.6);
			od += dens * dt / scale_h;
			float trans = exp(-od * 0.55);
			float phase = 0.55 + 2.4 * pow(max(dot(rd, L), 0.0), 5.0);
			acc += tint * dens * (dt / scale_h) * sunvis * trans * phase;
		}
		ALBEDO = acc * intensity * visibility;
		ALPHA = 1.0;
	}
}
