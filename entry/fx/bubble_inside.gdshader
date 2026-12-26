shader_type spatial;
render_mode unshaded, shadows_disabled;
// The hollow of a bubble: plain where the piece is, with the rim's soft shadow round the edge, deepest at the top.

uniform vec4 colour : source_color = vec4(1.0);
uniform float radius = 0.125;

varying vec2 at;

void vertex() {
	at = vec2(VERTEX.x, -VERTEX.z) / radius;   // the disc lies flat before it is turned to the child
}

void fragment() {
	float shade = smoothstep(0.6, 0.93, length(at)) * (0.5 + 0.5 * at.y);
	ALBEDO = colour.rgb * (1.0 - 0.45 * shade);
}
