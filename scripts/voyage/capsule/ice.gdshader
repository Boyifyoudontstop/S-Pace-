shader_type spatial;
// A lump of ice round the valve, eaten away where the hand has rubbed.
render_mode cull_back, blend_mix, depth_draw_opaque;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float melt : hint_range(0, 1) = 0.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
	VERTEX += NORMAL * (texture(noise, vec2(UV.x, UV.y * 0.6)).r - 0.5) * 0.07;
}
void fragment() {
	float n = texture(noise, UV * 2.0).r;
	if (n < melt * 0.95 - 0.05) discard;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.42, 0.62, 0.74), vec3(0.88, 0.95, 1.0), fres * 0.7 + n * 0.3);
	ALPHA = mix(0.62, 0.95, fres) * (1.0 - melt * 0.4);
	ROUGHNESS = 0.15 + n * 0.4;
	SPECULAR = 0.7;
}
