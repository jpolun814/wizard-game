class_name StrokeReading
extends RefCounted

## What a stroke was read as: the gesture (a name from the templates or one of the shapes read from
## the stroke itself), how sure the read is (a certain read is 1.0),
## and what the arena needs to place the effect.

var gesture: String
var score: float
# how close the stroke is to the book's picture of the shape, where it was worked out with the read
# (below 0: not yet)
var likeness := -1.0
var info := {"radius": 0.0, "pieces": 1, "shapes": [], "line": PackedVector2Array(),
	"rect": Rect2()}


func _init(guess: String, guess_score: float) -> void:
	gesture = guess
	score = guess_score
