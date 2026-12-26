shader_type spatial;
render_mode unshaded, shadows_disabled;
// A bubble's rounded rim: light on its upper side, dark below, so it stands off the wall without any real light.

uniform vec4 colour : source_color = vec4(0.114, 0.114, 0.133, 1.0);

void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = colour.rgb * mix(0.55, 1.35, up * 0.5 + 0.5) + vec3(0.11, 0.115, 0.14) * smoothstep(0.25, 1.0, up);
}
