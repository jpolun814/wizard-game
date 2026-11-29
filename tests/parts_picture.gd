class_name PartsPicture
extends RefCounted

## For the checks, which have no screen to look at: one frame of a stack of parts laid together into one picture, as a PartsSprite draws it.


static func of(layers: Array, anim: String, frame: int) -> Image:
	var size: Array = PartFrames.manifest()["frame_size"]
	var picture := Image.create(size[0], size[1], false, Image.FORMAT_RGBA8)
	for frames: SpriteFrames in layers:
		var piece := frames.get_frame_texture(anim, frame) as AtlasTexture
		var atlas := piece.atlas.get_image()
		atlas.convert(Image.FORMAT_RGBA8)
		picture.blend_rect(atlas, Rect2i(piece.region), Vector2i(piece.margin.position))
	return picture
