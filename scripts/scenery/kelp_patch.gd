class_name KelpPatch
extends Node2D

## A stand of kelp on the sea floor (chapter 20): single strands, drawn in front of whoever is among
## them, with gaps between. The drawing is all there is to the hiding (see `lets_through`): what is
## behind a strand is hidden, what is in a gap is seen. The strands sway by the world's age, so
## every machine of a match has them in the same places. It slows whoever wades through it, as the
## Mudslide does.
## The strands are the jungle's hanging vine turned the right way up and dyed; the world's own
## colors do the rest.

const VINE := preload("res://art/props/kelp.png")
const SLOW_FOR := 0.35         # seconds of slowness each check gives
const TINT := Color(0.16, 0.42, 0.36, 0.92)

# where each strand stands: the world position of its foot (set before it enters the tree)
var bases: Array[Vector2] = []
var seed_value := 0
var seconds := 0.0         # the world's age, told every frame
var _area := Rect2()
var _strands: Array[Sprite2D] = []
# the box of a strand's picture, from its foot
var _strand: RectangleShape2D
var _strand_at := Vector2.ZERO
# where each strand is in its sway, so that no two sway together
var _phases := PackedFloat32Array()


func _ready() -> void:
	z_index = 2  # in front of the wizards, behind the pages
	add_to_group("covers")
	add_to_group("touchers")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tall := float(VINE.get_height())
	_area = Rect2(bases[0].x, bases[0].y - tall, 0.0, tall)
	var solid := Drawn.solid_box(VINE)
	_strand = RectangleShape2D.new()
	_strand.size = solid.size
	# (the vine is turned over and stood on its foot)
	_strand_at = Vector2(solid.get_center().x, -solid.get_center().y - tall * 0.5)
	for base in bases:
		var strand := Sprite2D.new()
		strand.texture = VINE
		strand.flip_v = true  # the vine hangs; kelp stands
		strand.centered = false
		strand.offset = Vector2(-VINE.get_width() * 0.5, -VINE.get_height())
		strand.position = base - global_position
		strand.modulate = TINT.lerp(Color(0.08, 0.3, 0.3, 0.92), rng.randf())
		_phases.append(rng.randf() * TAU)
		add_child(strand)
		_strands.append(strand)
		_area = _area.expand(Vector2(base.x - 24.0, base.y - tall)).expand(Vector2(base.x + 24.0, base.y))


func _process(_delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_process_body()
	PerfTimer.end(&"scenery")


## The body of _process (the wrapper above times it for the performance recorder).
func _process_body() -> void:
	for i in _strands.size():
		_strands[i].rotation = _sway(i, seconds)


## How far a strand leans at a world age: it sways from its foot.
func _sway(i: int, age: float) -> float:
	return sin(age * 1.1 + _phases[i]) * 0.07


## Whether a hitbox touches any strand, as they lean at a world age.
func _touches(hitbox: Touching, age: float) -> bool:
	if not drawn_box().intersects(hitbox.bounds):
		return false
	for i in bases.size():
		var at := Transform2D(_sway(i, age), bases[i]) * Transform2D(0.0, _strand_at)
		if hitbox.meets(_strand, at):
			return true
	return false


## What standing here does to a wizard's walk (the group "touchers"): a person's machine asks again
## for every tick it plays over, since this node does not run in a replay.
func touch(wizard: Wizard) -> void:
	# a dead wizard is not slowed; WizardStep calls this on every tick, so the slow is set on each tick
	# the wizard stands in the kelp (apply_debuff keeps the larger time: this holds it at its maximum)
	if not wizard.dead and _touches(Touching.of(wizard), World.seconds_of(get_tree())):
		wizard.apply_debuff("slow", SLOW_FOR)


## The room the patch takes up, in the world.
func area() -> Rect2:
	return _area


## Where the strands may be drawn: a swaying one reaches a little past the patch.
func drawn_box() -> Rect2:
	return _area.grow(24.0)


## How much of what is at a point shows through the strands drawn over it (see Sight).
func lets_through(point: Vector2) -> float:
	var through := 1.0
	if drawn_box().has_point(point):
		for strand in _strands:
			through *= PictureCover.lets_through(strand, point)
	return through


## Rewind: nothing it reads changes (its place and reach are fixed).
