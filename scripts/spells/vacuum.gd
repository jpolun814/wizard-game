class_name Vacuum
extends Node2D

## Vacuum: the air is drawn out of someone's lungs, drawn over them. They hold their breath, so
## they cannot chant, and the few seconds of air they have run down; when it is gone they
## suffocate. It lets go when the caster casts anything else or is hurt, and ends with them when
## they die or leave. A glassy bubble closes round the head, and the breath meter shows over it.
## Like every spell it has no side: whoever is under the sign is smothered, the caster too if they
## drew it over themselves.
##
## The bubbles are the one record of who is smothered: the lungs are set from those left on a body
## (`_breathe_by`). In a network game every machine has a bubble of its own from the cast, under one
## name, and the one that drives the caster decides when it ends early (see ThingNet).

const REACH := 90.0   # how close to the middle of the sign someone must be to be caught
# seconds it can last at most
const LONGEST := 14.0

var target: Wizard  # set by the arena, which finds who is under the sign
var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var _age := 0.0
var _held_up := false  # it has a caster to end with: one made with none holds by itself
var _rate := Lungs.DROWN_RATE  # what it drains a second, grown with the level in _ready
var _bubble: Sprite2D


## Whoever is closest to a point, if they are near enough to be under the sign. Only wizards
## breathe.
static func nearest_under(tree: SceneTree, point: Vector2) -> Wizard:
	return SpellTargets.nearest_to(SpellTargets.wizards(tree), point, REACH) as Wizard


## Lets go of everyone this wizard has smothered: they have cast something else.
static func release(tree: SceneTree, by: Wizard) -> void:
	for vacuum: Vacuum in tree.get_nodes_in_group("vacuums"):
		if vacuum.caster == by:
			vacuum.end()


## The body breathes again (a rest, a second chance): every bubble on it goes. This is asked on the
## machine that drives the body, which is not always the one that decides for a bubble, so that one
## is told too.
static func let_go_of(tree: SceneTree, body: Node) -> void:
	for vacuum: Vacuum in tree.get_nodes_in_group("vacuums"):
		if vacuum.target == body:
			ThingNet.strike(vacuum, 0.0, vacuum.global_position)
			vacuum.end()


## The lungs say what the bubbles left on a body say: the strongest of them, or nothing.
static func _breathe_by(tree: SceneTree, body: Wizard, leaving: Vacuum = null) -> void:
	var strongest: Vacuum = null
	for vacuum: Vacuum in tree.get_nodes_in_group("vacuums"):
		if vacuum != leaving and vacuum.target == body and (strongest == null
				or vacuum._rate > strongest._rate):
			strongest = vacuum
	if strongest != null:
		body.lungs.smother(true, strongest._rate, MatchStats.owner_of(strongest))
	else:
		body.lungs.smother(false)


func _ready() -> void:
	add_to_group("vacuums")
	add_to_group("held_up")
	_rate = Spell.grown_for("Vacuum", "harm", Lungs.DROWN_RATE, level)
	z_index = 9
	_breathe_by(get_tree(), target)
	_held_up = caster != null
	if _held_up:
		caster.damaged.connect(_on_caster_hurt)
	_bubble = Sprite2D.new()
	_bubble.texture = Fx.tex("circle_01")
	_bubble.scale = Vector2.ONE * (56.0 / Fx.TEX_SIZE)
	_bubble.modulate = Color(0.75, 0.92, 1.0, 0.9)
	add_child(_bubble)
	Sfx.cue("Vacuum", "dark_whoosh", global_position, -8.0)


func _on_caster_hurt(_amount: int) -> void:
	# (the hurt shown of a caster driven elsewhere may be lost on the way: the machine that drives
	# them says)
	if not caster.is_likeness():
		ThingNet.end(self)


## What the machine that decides for it says: it is over.
func heard(_what: Array) -> void:
	end()


## The machine that drives the body says they breathe (see let_go_of).
func struck(_damage: float, _at: Vector2) -> void:
	ThingNet.end(self)


## It is over: it holds nobody from this moment, though the node goes at the end of the frame.
func end() -> void:
	remove_from_group("vacuums")
	remove_from_group("held_up")
	if is_instance_valid(target):
		_breathe_by(get_tree(), target)
	queue_free()


## Whose spell holds this bubble: what casting anything else would end (see BrainHeld).
func holder() -> Wizard:
	return caster


## Moving does not end the bubble: only casting something else or being hurt does.
func ends_on_move() -> bool:
	return false


## Who the bubble is draining, at what rate a second, and how long it has left (see BrainHeld).
func drains() -> Node2D:
	return target


func drain_rate() -> float:
	return _rate


func time_left() -> float:
	return maxf(LONGEST - _age, 0.0)


func _physics_process(delta: float) -> void:
	_age += delta
	# (a breath run out is no blow, and one who leaves says nothing: every machine knows who is gone)
	var bereft := _held_up and (not is_instance_valid(caster) or caster.dead)
	if bereft or not is_instance_valid(target) or target.dead or _age >= LONGEST:
		end()
		return
	global_position = target.center() + Vector2(0.0, -20.0)
	# the bubble draws in and out with the failing breath
	_bubble.scale = Vector2.ONE * ((54.0 + sin(_age * 7.0) * 3.0) / Fx.TEX_SIZE)


func _exit_tree() -> void:
	if is_instance_valid(target):
		_breathe_by(get_tree(), target, self)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])
