shader_type canvas_item;

// The ring a wizard takes on while its buttons are held (scripts/wizard/casting_glow.gd). It is put on the
// wizard's CanvasGroup (PartsSprite), so it follows the body's whole silhouette, not each part.
// A CanvasGroup's children are drawn into the screen buffer first, so the body's picture is read from
// screen_texture, not TEXTURE. Outward from the body: one ring of the school's colour, 4 art pixels wide,
// then a 1 art pixel dark border. The ring grows outward over the first three seconds; once full it pulses white while held.
// Its band comes from the true distance to the body, so it has no gaps.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 ring_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);  // the school's colour
uniform float strength = 0.0;  // 0 (no ring, body exactly as it was) to 1 (full)
uniform float art_pixel = 1.5;  // screen pixels per art pixel: the canvas scale (1 art pixel = 1 world pixel)
uniform float ring_grown = 0.0;  // how far the ring has grown, 0 to 1 (it is full at 1)
uniform float flare = 0.0;  // 0 to 1: how bright the ring is flashed toward the flare tint, at each pulse
uniform vec3 flare_tint = vec3(1.0, 1.0, 1.0);  // the colour the pulse flashes toward (white, or grey for Air)
uniform float flare_amount = 0.85;  // how much of the tint the pulse brings in at its peak (less for grey, as it is darker)

const vec3 DARK = vec3(0.04, 0.03, 0.06);
const float RING = 4.0;  // the ring's width, in art pixels: as thick as the first and second rings together (2 + 2)
const float GAP = 1.0;  // the dark border after the ring, in art pixels, between pulses
const float RIPPLE = 2.0;  // how far the outer edge moves in and out, in art pixels
const float REACH = 7.0;  // how far the search for the body looks, in art pixels: the widest the ring and its border get (4 + 2 wave + 1 border)

// Distance in art pixels from this pixel to the nearest body pixel (within REACH).
// Uses 12 radial directions stepping inward from outer radius to 1 — ~5x fewer taps than the
// full 15x15 box loop with the same smooth silhouette ring.
float body_distance(vec2 uv, vec2 step) {
	float best = REACH + 1.0;
	for (int d = 1; d <= 7; d++) {
		float r = float(d);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.52359878; // TAU / 12
			vec2 off = vec2(cos(a), sin(a)) * r * step;
			if (texture(screen_texture, uv + off).a > 0.5) {
				return r;
			}
		}
	}
	return best > REACH ? 1000.0 : best;
}

void fragment() {
	vec4 own = texture(screen_texture, SCREEN_UV);
	vec4 out_col = own;
	if (out_col.a > 0.0001) {
		out_col.rgb /= out_col.a;  // the screen buffer holds premultiplied colour
	}
	if (strength > 0.0 && own.a < 0.5) {
		float d = body_distance(SCREEN_UV, SCREEN_PIXEL_SIZE * art_pixel);
		// the outer edge ripples a little, slowly, so the ring looks alive (a wave about 60 screen pixels long)
		float width = RING * ring_grown;
		float edge = width + RIPPLE * sin(TIME * 3.0 + SCREEN_UV.x / SCREEN_PIXEL_SIZE.x * 0.1 + SCREEN_UV.y / SCREEN_PIXEL_SIZE.y * 0.08) * ring_grown;
		if (width > 0.0 && d < edge) {
			out_col = vec4(mix(ring_color.rgb, flare_tint, flare * flare_amount), strength);
		} else if (width > 0.0 && d >= edge && d < edge + GAP) {
			out_col = vec4(DARK, strength);
		}
	}
	// COLOR carries the group's own tint (the Sneak fade), so it is multiplied, never replaced
	COLOR *= out_col;
}
