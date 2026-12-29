shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The dark runner the ball plays on: whatever the real table looks like, every ball stands out on it.

uniform vec2 size = vec2(0.6, 1.5);
uniform vec3 cloth : source_color = vec3(0.118, 0.184, 0.37);
uniform vec3 thread : source_color = vec3(0.93, 0.86, 0.7);
uniform float corner = 0.06;

float box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = box(p, size * 0.5, corner);
	if (d > 0.0) {
		discard;
	}
	float soft = fwidth(d) + 0.0005;
	float line = 1.0 - smoothstep(0.0015, 0.0015 + soft, abs(d + 0.022));
	ALBEDO = mix(cloth, thread, line * 0.75);
}
