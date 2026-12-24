shader_type spatial;
// Light seen from the side: lamp cones and jets.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.85, 0.6);
uniform float power = 0.1;
uniform float sharp = 1.6;
void fragment() {
	float along = clamp(1.0 - UV.y * 2.0 + 0.0, 0.0, 1.0);   // the side of a cylinder mesh is the top half of its UVs
	float side = pow(abs(dot(normalize(NORMAL), VIEW)), 2.0);
	ALBEDO = col * power * pow(along, sharp) * side;
}
