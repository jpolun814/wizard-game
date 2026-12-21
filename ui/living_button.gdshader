shader_type canvas_item;

// B1 Enchanted Aether & Silver living touch on buttons (scripts/ui/living_skin.gd):
// side mana crystals breathe cyan-violet, a diagonal silver-aether sheen sweeps smoothly
// across on hover/focus, and a radial mana ripple expands briefly on press.

uniform vec2 size = vec2(100.0, 40.0);
uniform float pulse_seconds = 2.8;
uniform float wash_seconds = 3.8;
uniform float active = 0.0;      // 0 at rest, 1 while hovered or focused
uniform float ripple = 0.0;      // 0..1 expanding press burst (1 = off / finished)

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec4 c = COLOR;
	float pulse = 0.5 + 0.5 * sin(TIME * 6.2831853 / pulse_seconds);
	// Glowing side mana crystals (cyan-violet B1 aura).
	float from_end = min(at.x, size.x - at.x) / max(size.x, 1.0);
	float gem = smoothstep(0.18, 0.07, from_end) * step(abs(at.y - size.y * 0.5), size.y * 0.34);
	c.rgb += gem * (0.35 + 0.65 * pulse) * active * vec3(0.24, 0.34, 0.56) * c.a;
	// Subtle silver-aether diagonal shimmer sweep.
	float along = fract(TIME / wash_seconds) * 1.6 - 0.3;
	float u = (at.x + at.y * 0.35) / max(size.x, 1.0) - along;
	float band = exp(-u * u * 42.0);
	c.rgb = mix(c.rgb, vec3(0.76, 0.88, 1.0), band * active * 0.32 * c.a);
	// Subtle breathing border rim glow when active.
	float edge_x = min(at.x, size.x - at.x);
	float edge_y = min(at.y, size.y - at.y);
	float rim = smoothstep(4.0, 0.5, min(edge_x, edge_y));
	c.rgb += rim * (0.55 + 0.45 * pulse) * active * vec3(0.18, 0.24, 0.42) * c.a;
	// Expanding radial mana ripple on click/press.
	if (ripple < 1.0 && ripple > 0.0) {
		float dist = length((at - size * 0.5) / max(size * 0.5, vec2(1.0)));
		float ring = exp(-pow(dist - ripple * 1.4, 2.0) * 32.0);
		c.rgb += ring * (1.0 - ripple) * vec3(0.55, 0.72, 1.0) * c.a;
	}
	COLOR = c;
}
