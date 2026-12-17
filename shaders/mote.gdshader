shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform float strength = 0.0;
varying float v_fade;
void vertex() {
	vec3 vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(vp);
	v_fade = smoothstep(6.0, 40.0, d) * smoothstep(320.0, 120.0, d);
	// streak tails are dimmer than heads
	v_fade *= 0.3 + 0.7 * clamp(VERTEX.z + 0.5, 0.0, 1.0);
}
void fragment() {
	ALBEDO = vec3(1.0, 0.95, 0.85) * strength * v_fade * 2.0;
	ALPHA = 1.0;
}
