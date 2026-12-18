shader_type canvas_item;

// The skin's living touch on a button (see scripts/ui/living_skin.gd): the two gems at the
// ends glow and dim, and a soft lilac light washes across from left to right, again and again.
// The button's own size is handed in, so the gems sit at its ends whatever its width.

uniform vec2 size = vec2(100.0, 40.0);
uniform float pulse_seconds = 3.0;  // one glow and dim of the gems
uniform float wash_seconds = 5.0;   // one lilac light across the button
uniform float active = 0.0;      // 0 at rest, 1 while the pointer is on the button (eased by living_skin.gd)

varying vec2 at;

void vertex() {
	at = VERTEX;  // where on the button this pixel is, in its own pixels
}

void fragment() {
	vec4 c = COLOR;  // the button as drawn, before the living touch
	float pulse = 0.5 + 0.5 * sin(TIME * 6.2831853 / pulse_seconds);
	// the gems: a band at each end, mid height
	float from_end = min(at.x, size.x - at.x) / size.x;
	float gem = smoothstep(0.17, 0.08, from_end) * step(abs(at.y - size.y * 0.5), size.y * 0.3);
	c.rgb += gem * pulse * active * vec3(0.30, 0.18, 0.40) * c.a;
	// the wash: a soft band of lilac light moving across
	float along = fract(TIME / wash_seconds) * 1.5 - 0.25;
	float d = at.x / size.x - along;
	float band = exp(-d * d * 50.0);
	c.rgb = mix(c.rgb, vec3(0.79, 0.66, 1.0), band * active * 0.35 * c.a);
	COLOR = c;
}
