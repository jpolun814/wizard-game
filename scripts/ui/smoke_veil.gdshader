shader_type canvas_item;
// The haze of SmokeVeil: ash drifting over what the smoke hides (where `mask` says).
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D haze : filter_linear, repeat_enable;
uniform vec2 drift;
void fragment() {
	float hidden = texture(mask, UV).r;
	vec4 near = texture(haze, UV * vec2(2.2, 1.3) + drift);
	vec4 far = texture(haze, UV * vec2(3.4, 2.0) - drift * 0.6 + vec2(0.37, 0.61));
	float cloud = clamp(near.a * 0.6 + far.a * 0.5, 0.0, 1.0);
	vec3 ash = mix(vec3(0.30, 0.25, 0.22), vec3(0.50, 0.44, 0.38), cloud);
	COLOR = vec4(ash, hidden * (0.96 + cloud * 0.04));
}
