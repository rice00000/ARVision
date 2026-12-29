shader_type spatial;
// A plastic ball: one colour, or six gores of two colours, so that its rolling shows.

uniform vec3 colour : source_color = vec3(1.0, 0.82, 0.12);
uniform vec3 other : source_color = vec3(0.09, 0.14, 0.23);
uniform bool striped = false;
// Some light of its own: a dimmed or badly lit room does not swallow it.
uniform float glow = 0.3;

varying vec3 at;

void vertex() {
	at = normalize(VERTEX);
}

void fragment() {
	vec3 paint = colour;
	if (striped) {
		float gore = sin(atan(at.x, at.z) * 3.0);
		float edge = fwidth(gore) + 0.02;
		paint = mix(colour, other, smoothstep(-edge, edge, gore));
		paint = mix(paint, colour, smoothstep(0.955, 0.965, abs(at.y)));
	}
	ALBEDO = paint;
	EMISSION = paint * glow;
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
}
