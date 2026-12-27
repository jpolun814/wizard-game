class_name IcePrison
extends Node2D

## Ice Prison: draw a box and it fills with ice. Anyone whose body is inside it is frozen solid:
## enemies can't move
## or attack until it thaws, and an Air or Earth spell shatters them out of it for extra damage. Ice
## enemies shrug
## it off. Drawn around nobody, it freezes nothing: the cold breaks up in a puff of frost.

const FREEZE_SECONDS := 4.0
const MIN_SIZE := 24.0
const MAX_SIZE := 160.0

# the block round a wizard: past the body on every side, and over the hood
const WIZARD_BLOCK := Vector2(68.0, 104.0)
const ROOM := Vector2(26.0, 22.0)  # how much bigger than a walker its block is


var level := 1  # the spell's level when cast (SpellCast.add sets it)
var freeze_seconds := FREEZE_SECONDS  # grown with the level in _ready
var rect := Rect2()   # the box as drawn, in world space; set before adding to the tree
# true when it is made again for one who came in late: who is in the ice is said, and none is frozen
var late := false
var only: Node2D  # the one body it is made round, when the cold itself takes hold (see Blizzard)
var held := PackedStringArray()  # the names of those in the ice
var _age := 0.0
var _life := 0.6
var _encased := []     # each body in ice: {"body", "block": the picture of its block of ice}
func _ready() -> void:
	freeze_seconds = Spell.grown_for("Ice Prison", "seconds", FREEZE_SECONDS, level)
	var size := rect.size.clamp(Vector2.ONE * MIN_SIZE, Vector2.ONE * MAX_SIZE)
	rect = Rect2(rect.get_center() - size * 0.5, size)
	global_position = rect.get_center()
	z_index = 3
	if late:
		return
	var caught: Array[Node2D] = []
	if only != null:
		caught.append(only)
	else:
		caught = Touching.touched(get_tree(), Touching.box(rect.size), Transform2D(0.0, global_position))
	if caught.is_empty():
		Fx.burst(get_parent(), global_position, Color("#dff6ff"), 8, 60.0, 0.4, true, "star_04")
		queue_free()
		return
	Sfx.cue("Ice Prison", "ice", global_position)
	for body in caught:
		# ice holds a wet body longer, whoever it is
		var seconds: float = Substances.frozen_for(body, freeze_seconds)
		if body is Mob:
			if not body.freeze(seconds):
				FloatText.spawn(get_parent(), body.center() + Vector2(0, -30), "Immune", Color("#bfe9ff"), 0.8)
				continue
		elif not body.freeze(seconds):
			continue
		_encase(body)
		_life = maxf(_life, seconds)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var burst := PixelFx.play(get_parent(), global_position,
		"ice_burst_100" if roundf(rect.size.x / 70.0) < 2.0 else "ice_burst_200", 28.0)
	burst.z_index = 5


func _encase(body: Node2D) -> void:
	var block_size: Vector2 = body.body_extent() + ROOM if body is Mob else WIZARD_BLOCK
	held.append(body.name)
	_encased.append({"body": body, "block": RockArt.ice_block(block_size.x, block_size.y,
		int(global_position.x) + _encased.size())})


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_life", "held"])


func show_standing(_said: Dictionary) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var names := held.duplicate()
	held.clear()
	for body_name: String in names:
		var body := get_parent().get_node_or_null(NodePath(body_name)) as Node2D
		if body != null:
			_encase(body)


func _physics_process(delta: float) -> void:
	_age += delta
	queue_redraw()
	for entry: Dictionary in _encased.duplicate():
		# (gone from the world: asked before it is read into a typed variable, which a freed body cannot
		# be)
		if not is_instance_valid(entry["body"]):
			_encased.erase(entry)
			continue
		var body: Node2D = entry["body"]
		# thawed, or broken out of it (a wizard on another machine is told it a moment late)
		if (_age > 1.0 and not body.is_frozen()) or _age >= _life:
			if is_instance_valid(body):
				Shatter.spawn(get_parent(), body.center(), Color("#cdeeff"))
				Sfx.cue("Ice Prison", "shatter", body.center())
			_encased.erase(entry)
	if _age >= _life or (_age > 1.0 and _encased.is_empty() and _life > 0.6):
		queue_free()


## The ice round each frozen body: a block of it that covers the whole body, growing from the ground
## up.
func _draw() -> void:
	var fade := clampf((_life - _age) / 0.4, 0.0, 1.0)
	var grow := clampf(_age / 0.18, 0.0, 1.0)
	for entry: Dictionary in _encased:
		if not is_instance_valid(entry["body"]):
			continue
		var body: Node2D = entry["body"]
		var block: ImageTexture = entry["block"]
		var size := block.get_size() * RockArt.BLOCK
		# the block stands on the ground under the body
		var feet: Vector2 = body.global_position - global_position + Vector2(0.0, 6.0)
		var shown := size.y * grow
		var rect := Rect2(feet + Vector2(-size.x * 0.5, -shown), Vector2(size.x, shown))
		draw_texture_rect_region(block, rect,
			Rect2(0.0, block.get_height() * (1.0 - grow), block.get_width(), block.get_height() * grow),
			Color(1, 1, 1, fade))
