shader_type canvas_item;

// The wizard's sprite (each part of one made of parts is drawn with it). Cuts the body off at a line while it is stuck in the ground (cut).
// Places are measured from the sprite's own middle, never by UV: a part's picture is a piece of an atlas.

uniform float cut = 1.0e9;                      // nothing lower than this is drawn, measured from the sprite's middle
uniform float obsidian = 0.0;                   // 0 to 1: how far the body has turned to black glass
uniform float aura = 0.0;                       // 0 to 1: how strongly a blood veil tints the body red
uniform float stone = 0.0;                      // 0 to 1: how far the gray of the picture is the world's ground (a Golem)
uniform sampler2D ground : filter_nearest, repeat_enable;  // the ground's own texture, which the stone is cut from
// Optional runtime palette recolor (replaces the magenta key ramp written by build.py).
uniform bool use_palette = false;
uniform vec4 pal_0 : source_color = vec4(1.0);
uniform vec4 pal_1 : source_color = vec4(1.0);
uniform vec4 pal_2 : source_color = vec4(1.0);
uniform vec4 pal_3 : source_color = vec4(1.0);

varying vec2 reach;  // where this pixel is in the world, measured from the sprite's origin: the stone moves with the body
varying vec2 place;  // where it is in the sprite
// The sprite's modulate. In fragment(), COLOR already has the texture multiplied in, so the plain modulate is
// carried over from the vertex stage instead.
varying vec4 modulate_color;

void vertex() {
	modulate_color = COLOR;
	place = VERTEX;
	reach = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - MODEL_MATRIX[3].xy;
}

void fragment() {
	if (place.y > cut) {
		discard;
	}
	vec4 tex = texture(TEXTURE, UV);
	if (use_palette && tex.a > 0.0 && abs(tex.r - tex.b) < 0.02 && tex.g < tex.r - 0.05) {
		float f = tex.g;
		float k = (tex.r - f) / max(1.0 - f, 0.01);
		vec3 mapped = k >= 0.835 ? pal_0.rgb : k >= 0.624 ? pal_1.rgb : k >= 0.388 ? pal_2.rgb : pal_3.rgb;
		tex.rgb = mix(mapped, vec3(1.0), f);
	}
	vec4 c = tex * modulate_color;
	if (stone > 0.0) {
		// The gray of the picture is stone: the ground's own texture, at the ground's own size, shaded as the picture is.
		float gray = 1.0 - smoothstep(0.04, 0.14, max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)));
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		vec3 rock = texture(ground, reach / vec2(textureSize(ground, 0))).rgb;
		float outline = 1.0 - smoothstep(0.2, 0.35, lum);  // the picture's darkest lines stay dark, so the figure is still drawn
		float shaded = lum / 0.59;
		c.rgb = mix(c.rgb, rock * mix(0.7 + 1.0 * shaded, shaded * 0.9, outline), gray * stone);
	}
	if (obsidian > 0.0) {
		// Obsidian: nearly black, with a hard bright sheen that runs across it and a pinprick of light where the picture was bright.
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		vec3 glass = vec3(0.012, 0.01, 0.022) + lum * vec3(0.05, 0.045, 0.09);
		float p = fract(place.x / 254.0 * 1.4 + place.y / 138.0 * 0.9 - TIME * 0.55);
		float sheen = smoothstep(0.07, 0.0, abs(p - 0.5) - 0.02);
		float edge = smoothstep(0.55, 0.9, lum);
		glass += vec3(0.75, 0.8, 1.0) * (sheen * (0.35 + lum) + edge * 0.35);
		c.rgb = mix(c.rgb, glass, obsidian);
	}
	if (aura > 0.0) {
		float beat = 0.75 + 0.25 * sin(TIME * 5.0);
		vec3 red = c.rgb * vec3(1.6, 0.35, 0.4) + vec3(0.18, 0.0, 0.02);
		c.rgb = mix(c.rgb, red, aura * 0.8 * beat);
	}
	COLOR = c;
}
