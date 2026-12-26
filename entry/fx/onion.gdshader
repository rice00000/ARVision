shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Onion glows without burning out: its own colours, soft shading from above so it stays round, a light rim. Its eyes and
// mouth are dark, so there is a face to find for a child who sees only blurs. In the model's own space +Z is up.

uniform sampler2D colours : source_color, filter_linear;
uniform bool eyes = false;
uniform float open = 1.0;    // the eyes: 0 is shut
uniform float mouth = 0.0;   // 0: a smile, 1: wide open
const vec3 DARK = vec3(0.012, 0.022, 0.06);
const float EYE_HEIGHT = 0.69;

varying vec3 spot;

void vertex() {
	if (eyes) {
		VERTEX.z = mix(EYE_HEIGHT, VERTEX.z, open);
	}
	spot = VERTEX;
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 up = VIEW_MATRIX[1].xyz;
	float facing = clamp(dot(normal, VIEW), 0.0, 1.0);
	if (eyes) {
		float shine = smoothstep(0.93, 0.95, dot(normal, normalize(VIEW + up * 0.7 - VIEW_MATRIX[0].xyz * 0.35)));
		ALBEDO = mix(DARK, vec3(1.0), shine * open);
	} else {
		vec3 body = texture(colours, UV).rgb;
		body *= mix(0.6, 1.05, smoothstep(-0.8, 0.9, dot(normal, up)));
		body = mix(body, vec3(0.75, 0.97, 1.0), 0.65 * pow(1.0 - facing, 3.0));
		vec2 lips = vec2(spot.x / 0.21, (spot.z - 0.24 - 1.6 * spot.x * spot.x) / mix(0.045, 0.12, mouth));
		float inside = 1.0 - smoothstep(0.85, 1.0, length(lips));
		ALBEDO = mix(body, DARK, spot.y < -0.5 ? inside : 0.0);
	}
}
