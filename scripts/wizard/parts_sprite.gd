class_name PartsSprite
extends AnimatedSprite2D

## A wizard's body. For a wizard made of parts, it draws nothing itself: it keeps the animation and
## the frame, and one sprite for each part, stacked back to front
## in a CanvasGroup, keeps the same ones. The group is drawn as one picture, so a body that fades
## shows no part through another. For any other figure (a bear, a
## golem, the older art) it is an ordinary AnimatedSprite2D: see wear_frames.
## Fade or color it with tint() and give it a material with shade(), not with `modulate` and
## `material`, which would miss the group.

var _group := CanvasGroup.new()
var _layers: Array[AnimatedSprite2D] = []
var _tint := Color.WHITE
var _look := ""  # the look of parts worn, "" for another figure


func _init() -> void:
	_group.name = "Parts"
	add_child(_group)
	_group.visible = false
	frame_changed.connect(_follow)
	animation_changed.connect(_follow)


## Puts on a look made of parts.
func wear(look: String) -> void:
	offset = PartFrames.OFFSET
	if look != _look:
		_look = look
		var parts := PartFrames.layers(look)
		while _layers.size() < parts.size():
			var layer := AnimatedSprite2D.new()
			layer.speed_scale = 0.0  # it never plays on its own: it is put on the body's frame
			_group.add_child(layer)
			_layers.append(layer)
		for k in _layers.size():
			_layers[k].visible = k < parts.size()
			_layers[k].sprite_frames = parts[k] if k < parts.size() else null
			_layers[k].material = material
	sprite_frames = PartFrames.clock()
	_group.visible = true
	tint(_tint)
	_follow()


## Puts on the frames of a figure that is not made of parts.
func wear_frames(frames: SpriteFrames) -> void:
	_group.visible = false
	sprite_frames = frames
	tint(_tint)


## Colors and fades the whole figure.
func tint(color: Color) -> void:
	_tint = color
	modulate = Color.WHITE if _group.visible else color
	_group.self_modulate = color  # (of the picture made of all the parts, not of each part)


func tinted() -> Color:
	return _tint


## The material the figure is drawn with.
func shade(with: Material) -> void:
	material = with
	for layer in _layers:
		layer.material = with


## A material for the whole picture of the parts, drawn after the layers (the casting outline, see
## CastingGlow). It is on the group, not on each layer, so the outline goes round the body's
## silhouette.
## A figure that is not made of parts has no group, so it gets no outline.
func outline(with: Material) -> void:
	_group.material = with
	# A CanvasGroup only draws as far as its children plus this margin, so the outer rings
	# (up to 10 art
	# pixels out) would be cut off square without it.
	_group.fit_margin = 12.0


## The look of parts it wears, or "" for another figure.
func look_worn() -> String:
	return _look if _group.visible else ""


func _process(_delta: float) -> void:
	_follow()  # (turning round and standing elsewhere send no signal)


func _follow() -> void:
	if not _group.visible:
		return
	for layer in _layers:
		if not layer.visible:
			continue
		if layer.sprite_frames.has_animation(animation):
			layer.animation = animation
			layer.frame = frame
		layer.flip_h = flip_h
		layer.offset = offset
