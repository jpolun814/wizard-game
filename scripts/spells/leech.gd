class_name Leech
extends Node2D

## Leech: a red tether from the caster to the wizard the stroke ran at. While it holds, every spell
## the caster casts costs the caster only half its
## stamina, and the other half is taken from the one on the tether (more than half at a higher
## level: see `share`). It breaks when the caster
## loses sight of the other (rock, smoke, or a fading that no hex of theirs shows), when they are
## too far apart, when
## either is beaten, after a long while, or when the caster casts Leech again. Blood spells (they
## cost maximum stamina) are not split.
## Like every spell it has no side: the tether is a rope between two bodies, and the caster is the
## one holding it.

# the farthest a wizard can be and be picked, and the farthest the tether holds
const REACH := 460.0
const AIM_CONE := 0.55     # radians either side of the stroke that a wizard may lie in to be picked
const LONGEST := 24.0      # seconds it lasts at most
const SHARE := 0.5         # the share of a spell's cost that falls on the one on the tether
const BEAD := 16.0         # the gap between the beads of the tether

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var caster: Wizard
var target: Wizard
var _age := 0.0


## The wizard a Leech stroke aimed at: the nearest in the way it points, in sight and within reach.
## Null when the stroke ran at no one.
static func pick(tree: SceneTree, from: Wizard, aim: float) -> Wizard:
	var best: Wizard = null
	var best_gap := REACH
	var start := from.center()
	for wizard: Wizard in SpellTargets.wizards(tree):
		if wizard == from or not WizardStatus.is_seen_by(wizard, from):
			continue  # (a faded wizard is found only by the one who hexed it)
		var to := wizard.center() - start
		var gap := to.length()
		if gap >= best_gap or absf(angle_difference(to.angle(), aim)) > AIM_CONE:
			continue
		if sees(from, wizard.center()):
			best_gap = gap
			best = wizard
	return best


## True when nothing solid and no smoke lies between a wizard and a point.
static func sees(from: Wizard, point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from.center(), point)
	query.collision_mask = 1
	if not from.get_world_2d().direct_space_state.intersect_ray(query).is_empty():
		return false
	return not SpellTargets.sight_blocked(from.get_tree(), from.center(), point, from)


## The tether this wizard holds, if any.
static func held_by(tree: SceneTree, wizard: Wizard) -> Leech:
	for leech: Leech in tree.get_nodes_in_group("leeches"):
		if leech.caster == wizard and not leech.is_queued_for_deletion():
			return leech
	return null


## The share of a spell's price that falls on the other end: more for a tether cast at a higher
## level, up to all of it.
func share() -> float:
	return minf(1.0, Spell.grown_for("Leech", "share", SHARE, level))


## The other end of a tether pays its part of a spell, on the machine that drives it (a likeness
## pays nothing). Whether there was a tether, and how much of the price falls on this end, is the
## caster's machine's to say, which paid the rest (see Casting.by): each end working it out for
## itself could charge one spell more than its price, or less.
static func charge(target: Wizard, cost: float) -> void:
	if target == null or target.dead:
		return
	WizardBody.drain(target, cost)
	Fx.burst(target.get_parent(), target.center(), SpellData.SCHOOL_COLORS["Blood"], 6, 70.0, 0.4,
		true)


func _ready() -> void:
	add_to_group("leeches")
	z_index = 7
	for other: Leech in get_tree().get_nodes_in_group("leeches"):
		if other != self and other.caster == caster:
			other.queue_free()  # one tether at a time
	Sfx.cue("Leech", "blood", caster.center(), -4.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if (_age >= LONGEST or not is_instance_valid(caster) or not is_instance_valid(target)
		or caster.dead or target.dead):
		_snap()
		return
	# (as `pick` asks it: a wizard who fades from sight is let go, unless the caster hexed them)
	if (caster.center().distance_to(target.center()) > REACH
			or not WizardStatus.is_seen_by(target, caster) or not sees(caster, target.center())):
		_snap()
		return
	queue_redraw()


func _snap() -> void:
	if is_queued_for_deletion():
		return
	if is_instance_valid(caster) and is_instance_valid(target):
		Fx.burst(get_parent(), (caster.center() + target.center()) * 0.5,
			SpellData.SCHOOL_COLORS["Blood"], 8, 90.0, 0.4, true)
	queue_free()


func _draw() -> void:
	if not is_instance_valid(caster) or not is_instance_valid(target):
		return
	var a := to_local(caster.center())
	var b := to_local(target.center())
	var gap := a.distance_to(b)
	var beads := maxi(1, int(gap / BEAD))
	var texture := Fx.tex("circle_05")
	var color: Color = SpellData.SCHOOL_COLORS["Blood"].lightened(0.15)
	for k in beads + 1:
		var along := float(k) / float(beads)
		var sway := sin(_age * 6.0 + float(k) * 0.9) * 2.5
		var at := a.lerp(b, along) + Vector2(0.0, sway)
		# a pulse runs along it, from the target to the caster
		var size := 6.0 + 2.0 * sin(_age * 9.0 - float(k) * 0.7)
		draw_texture_rect(texture, Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), false,
			color)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])
