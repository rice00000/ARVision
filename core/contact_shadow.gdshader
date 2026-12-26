shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never;

// Darkest under the middle, gone at the quad's edge.

instance uniform float dark = 0.5;

void fragment() {
	float inside = 1.0 - min(length(UV * 2.0 - 1.0), 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = dark * inside * inside * (3.0 - 2.0 * inside);
}
