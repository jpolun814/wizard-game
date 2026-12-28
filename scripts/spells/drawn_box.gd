class_name DrawnBox
extends Node2D

## The hitbox of a thing that is drawn as a box of its own: a page, a bush, a vine. It lies in the
## thing as a child, the size of the picture (`Drawn.solid_box`), and turns and moves with it.

var shape: RectangleShape2D


## The box of a picture, given as it lies from the thing's origin.
static func of(picture: Rect2) -> DrawnBox:
	var out := DrawnBox.new()
	out.shape = RectangleShape2D.new()
	out.shape.size = picture.size
	out.position = picture.get_center()
	out.add_child(ShapeView.area(out.shape))
	return out


## Whether a hitbox touches it, where the thing is now.
func touched_by(hitbox: Touching) -> bool:
	return hitbox.meets(shape, global_transform)


## What an AI wizard keeps of it (see SeenPage): the box's size, and where it lies from the thing.
## (Not the shape itself: a wizard's memory can outlast the thing.)
func facts() -> Dictionary:
	var from := (get_parent() as Node2D).global_position
	return {"box": shape.size, "off": global_position - from, "turn": global_rotation}
