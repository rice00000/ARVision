shader_type spatial;
render_mode depth_draw_always, cull_back, shadows_disabled, specular_disabled;

// The teaching hand: pale, a little see-through (it is not the child's own), with a dark edge, so that its shape
// stands out on white paper as well as on a dark table.
uniform vec3 colour : source_color = vec3(0.96, 0.9, 0.8);
uniform vec3 edge : source_color = vec3(0.08, 0.13, 0.22);
uniform float shown : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float rim = smoothstep(0.5, 0.75, 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0));
	ALBEDO = mix(colour, edge, rim);
	EMISSION = colour * 0.2 * (1.0 - rim);
	ROUGHNESS = 1.0;
	ALPHA = shown * mix(0.8, 1.0, rim);
}
