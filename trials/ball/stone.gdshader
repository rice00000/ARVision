shader_type spatial;
// A flat stone with a block-printed band of dots round its side, so that its turning shows as it tumbles.

uniform vec3 colour : source_color;
uniform vec3 ink : source_color;
uniform float tall = 0.043;
uniform float dots = 9.0;
// Some light of its own: a dimmed or badly lit room does not swallow it.
uniform float glow = 0.22;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float round_it = atan(at.x, at.z) / TAU * dots;
	vec2 cell = vec2((fract(round_it) - 0.5) * TAU * length(at.xz) / dots, at.y);
	float edge = fwidth(length(cell)) + 0.0005;
	float dot_ink = 1.0 - smoothstep(tall * 0.17, tall * 0.17 + edge, length(cell));
	vec3 paint = mix(colour, ink, dot_ink);
	ALBEDO = paint;
	EMISSION = paint * glow;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
}
