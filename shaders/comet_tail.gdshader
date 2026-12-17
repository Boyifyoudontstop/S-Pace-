shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.5, 0.8, 1.0);
uniform float strength = 1.0;
uniform float vis = 1.0;
uniform float height = 1.0;
uniform float coma = 0.0;
varying vec3 v_obj;
void vertex() { v_obj = VERTEX; }
void fragment() {
	float t = clamp(0.5 - v_obj.y / height, 0.0, 1.0);
	float rim = abs(dot(NORMAL, VIEW));
	float soft = pow(rim, 1.6);
	float streak = 0.55 + 0.45 * vnoise(vec3(atan(v_obj.x, v_obj.z) * 6.0, v_obj.y * 0.00004, 3.0));
	float a = coma > 0.5 ? pow(rim, 2.5) : pow(1.0 - t, 2.2) * soft * streak;
	ALBEDO = tint * a * strength * vis;
	ALPHA = 1.0;
}
