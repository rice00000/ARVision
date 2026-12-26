// Adapted from miwls, "simple glass broken" (CC0), Godot Shaders.
// Delay, gravity and rotation moved from screen reconstruction to real 3D
// Voronoi vertices. One mesh, no screen texture or per-piece physics. Until it breaks
// only the cracks between the pieces show, out to a share of the hole. The middle
// pieces move on the frame of the hit that breaks it; outer ones follow.
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D picture : source_color, repeat_disable;
uniform bool has_picture = false;
uniform bool broken = false;
uniform float cracks = 0.0; // how far they reach, as a share of the hole
uniform float strength = 1.0; // of the cracks, before it breaks
uniform float age = 0.0;
uniform vec3 flow = vec3(1.0, 0.0, 0.0);
uniform vec3 gravity = vec3(0.0, -2.6, 0.0);
uniform vec2 size = vec2(2.4, 1.7);
varying float life;
varying float spread;
varying float out_at; // 0 in the middle, 1 at the hole's edge

void vertex() {
	out_at = length(VERTEX.xy / size) * 2.0;
	vec3 centre = vec3(CUSTOM0.xy, 0.0);
	float rnd = CUSTOM0.w;
	float delay = length(centre.xy / size) * 0.16 + rnd * 0.05;
	float t = broken ? max(0.0, age - delay) : 0.0;
	life = t;
	spread = smoothstep(0.0, 0.03, age);
	float a = (rnd - 0.5) * 3.5 * t;
	vec3 axis = normalize(vec3(rnd + 0.3, 0.5, 1.0 - rnd));
	vec3 p = VERTEX - centre;
	p *= 1.0 - 0.04 * smoothstep(0.0, 0.2, t);
	vec3 rotated = p * cos(a) + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - cos(a));
	vec3 drift = vec3(centre.xy * 0.8, 0.3 + rnd * 0.2) + flow * 0.8;
	VERTEX = centre + rotated + drift * t + gravity * t * t * 0.5;
}

void fragment() {
	if (!broken) {
		// A dark crack with a pale edge shows on any wall.
		float line = 1.0 - smoothstep(0.07, 0.1, UV2.x);
		float reach = 1.0 - smoothstep(cracks * 0.85, cracks, out_at);
		ALBEDO = mix(vec3(0.92, 0.9, 0.84), vec3(0.03, 0.025, 0.02), line);
		ALPHA = (1.0 - smoothstep(0.13, 0.17, UV2.x)) * reach * step(0.001, cracks) * strength;
	} else {
		vec3 base = has_picture ? texture(picture, UV).rgb : vec3(0.72, 0.68, 0.59);
		float seam = (1.0 - smoothstep(0.0, 0.07, UV2.x)) * spread;
		ALBEDO = mix(base * COLOR.rgb, vec3(0.05, 0.04, 0.03), seam);
		ALPHA = 1.0 - smoothstep(0.8, 1.5, life);
	}
}
