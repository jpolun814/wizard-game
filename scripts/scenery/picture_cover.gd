class_name PictureCover
extends RefCounted

## How much a picture drawn over a place lets through there, read from the picture itself: its own
## alpha at that pixel, and the see-through of the sprite and of what holds it. A cloud and a strand
## of kelp hide by this and nothing else, so whoever looks (a screen, a brain, a creature, the
## dedicated server) takes as covered what is drawn as covered.

# texture -> its picture, read back from it once
static var _images := {}


## 1 where the sprite draws nothing over the point, 0 where nothing shows through it.
static func lets_through(sprite: Sprite2D, point: Vector2) -> float:
	var rect := sprite.get_rect()
	var at := sprite.to_local(point) - rect.position
	if sprite.flip_h:
		at.x = rect.size.x - at.x
	if sprite.flip_v:
		at.y = rect.size.y - at.y
	var opacity := sprite.self_modulate.a
	var item: CanvasItem = sprite
	while item != null:
		opacity *= item.modulate.a
		item = item.get_parent() as CanvasItem
	return square_lets_through(sprite.texture, Rect2(Vector2.ZERO, rect.size), at, opacity)


## The same of a picture drawn by hand: stretched over `square`, at this opacity, asked at a point
## of the square's own space.
static func square_lets_through(texture: Texture2D, square: Rect2, at: Vector2,
	opacity: float) -> float:
	if not square.has_point(at):
		return 1.0
	var image: Image = _images.get(texture)
	if image == null:
		image = texture.get_image()
		_images[texture] = image
	var pixel := Vector2i((at - square.position) / square.size * Vector2(image.get_size()))
	return 1.0 - image.get_pixelv(pixel.min(image.get_size() - Vector2i.ONE)).a * opacity
