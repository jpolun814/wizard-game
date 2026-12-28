shader_type canvas_item;
// Eclipse's dark round whoever is watching, with holes where something lights the ground.
uniform vec2 size;
uniform vec2 center;
uniform float radius;
uniform float strength;
uniform vec4 lights[16];
void fragment() {
	vec2 p = UV * size;
	// (the same dark as `dark_at` below, which says who is hidden by it)
	float dark = mix(0.3, 1.0, smoothstep(radius * 0.75, radius * 1.25, distance(p, center)));
	for (int i = 0; i < 16; i++) {
		dark *= smoothstep(lights[i].z * 0.45, lights[i].z, distance(p, lights[i].xy));
	}
	COLOR = vec4(0.02, 0.0, 0.06, dark * strength);
}
