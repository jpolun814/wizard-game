shader_type canvas_item;

// Slides a mud pit's sand sideways on the graphics card, so the pit is drawn once and not again for
// every step of its churning (see Mudslide). The texture must repeat.

uniform float speed = 6.0; // pixels a second

void vertex() {
	UV.x += TIME * speed * TEXTURE_PIXEL_SIZE.x;
}
