class_name LavaSplash
extends Node2D

## The burst of a lava ball where it lands (art/fx/blast_small.png, standing on the point struck).
## It burns whoever its fire meets as it spreads, each once: what is shown now is what burns. After
## the widest of it, it thins into smoke, which does no harm.

const PICTURE := "blast_small"
const FPS := 20.0
const FIRE_FRAMES := 5  # the frames in which it is still spreading

var harm := 0
var _age := 0.0
var _burned: Array[int] = []  # whom it has burned


## Bursts at a point; `met` is the body the ball itself struck, if it struck one.
static func burst(parent: Node, at: Vector2, amount: int, met: Node2D = null) -> void:
	var splash := LavaSplash.new()
	splash.harm = amount
	splash.position = at
	parent.add_child(splash)
	if met != null:
		splash._burn(met)
	splash._spread()


## The shape of one frame, from the point struck.
static func shape(frame: int) -> Drawn:
	var picture := PixelFx.frames(PICTURE, FPS).get_frame_texture("default", frame)
	return Drawn.of([picture], Vector2(-picture.get_width() * 0.5, -picture.get_height()))


func _ready() -> void:
	PixelFx.play(get_parent(), global_position, PICTURE, FPS, 1.0, Color.WHITE, true)


## One source of harm with all it burns (see Wizard.take_damage).
func hit_source() -> Object:
	return self


func _physics_process(delta: float) -> void:
	_age += delta
	if _age * FPS >= FIRE_FRAMES:
		queue_free()
		return
	_spread()


func _spread() -> void:
	var fire := shape(floori(_age * FPS))
	var at := Transform2D(0.0, global_position)
	for body: Node2D in SpellTargets.all(get_tree()):
		if fire.meets(Touching.of(body), at):
			_burn(body)


func _burn(body: Node2D) -> void:
	if body.get_instance_id() in _burned:
		return
	_burned.append(body.get_instance_id())
	SpellTargets.hurt(body, harm, "Fire", true, true, self)
