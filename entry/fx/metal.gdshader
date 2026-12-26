shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Brass, steel and enamel that catch the light as the head moves, cheap enough for a Quest: no lights, one texture
// read. `room` is a small picture of a room in a mirror ball seen from above (tools/models/metal.py), so nothing else
// in the scene (a trial's shapes least of all) changes with it. The colour's alpha: 1 = bare metal, 0 = enamel.

uniform sampler2D room : source_color, filter_linear_mipmap, repeat_disable;
uniform float light = 2.2;

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 mirrored = reflect(-VIEW, normal);
	float height = dot(mirrored, up);
	vec2 at = vec2(dot(mirrored, VIEW_MATRIX[0].xyz), dot(mirrored, VIEW_MATRIX[2].xyz));
	at = at / (2.0 * sqrt(2.0 * max(1.0 + height, 0.001))) + 0.5;
	vec3 seen = textureLod(room, vec2(at.x, 1.0 - at.y), mix(4.0, 1.2, COLOR.a)).rgb * light;
	float edge = pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 4.0);
	vec3 enamel = COLOR.rgb * (0.7 + 0.3 * dot(normal, up)) + seen * (0.05 + 0.25 * edge);
	vec3 metal = seen * mix(COLOR.rgb, vec3(1.0), 0.5 * edge) + COLOR.rgb * 0.08;
	ALBEDO = mix(enamel, metal, COLOR.a);
}
