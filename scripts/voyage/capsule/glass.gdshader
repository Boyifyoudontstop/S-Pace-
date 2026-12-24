shader_type spatial;
// The window: clear in the middle, frost creeping in from the rim when the cabin is cold.
render_mode blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float frost : hint_range(0, 1) = 0.4;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x);
	float fern = texture(noise, vec2(a * 0.8, r * 0.35)).r * 0.5 + texture(noise, p * 1.3).r * 0.35 + texture(noise, p * 5.0).r * 0.15;
	float edge = r + (fern - 0.5) * 0.75;
	float f = smoothstep(1.12 - frost * 0.85, 1.32 - frost * 0.7, edge);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = mix(vec3(0.10, 0.18, 0.2), vec3(0.72, 0.86, 0.95) * (0.6 + fern * 0.6), f);
	ALPHA = clamp(0.03 + fres * 0.25 + f * (0.45 + 0.4 * fern), 0.0, 0.92);
	ROUGHNESS = mix(0.05, 0.7, f);
	SPECULAR = 0.6;
}
