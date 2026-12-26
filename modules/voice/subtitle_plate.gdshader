shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled;
// The subtitle's plate: solid and dark, with round corners and a soft raised edge, always facing the eyes.

uniform vec3 colour : source_color = vec3(0.09, 0.11, 0.17);
uniform vec2 size = vec2(0.4, 0.1);   // metres
uniform float corner = 0.026;
uniform float edge = 0.007;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 from = abs(UV - 0.5) * size - size * 0.5 + corner;
	float out_by = length(max(from, 0.0)) + min(max(from.x, from.y), 0.0) - corner;
	float soft = fwidth(out_by);
	float roll = smoothstep(-edge, 0.0, out_by);
	float up = clamp((0.5 - UV.y) * size.y / (size.y * 0.5 - corner * 0.5), -1.0, 1.0);   // lit from above
	ALBEDO = colour * (1.0 - 0.5 * roll * max(-up, 0.0)) + vec3(0.13, 0.14, 0.17) * roll * max(up, 0.0);
	ALPHA = 1.0 - smoothstep(-soft, 0.0, out_by);
}
