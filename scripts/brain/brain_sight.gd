class_name BrainSight
extends RefCounted

## What an AI wizard knows of the others from what its eyes have shown it: where each was last seen,
## the shadow it takes for a rival, and the shots it sees
## coming. A person looks at one thing at a time and takes in the rest a moment late, and so does
## this.

# seconds a rival gone out of sight is still thought to be where it was last seen
const REMEMBER := 8.0
const ATTENTION_CONE := 0.8  # radians either side of the way to its rival that it watches closely
const WARY_SIZE := 110.0   # a stroke this long on the screen is a shape, not a flick
const WARY_REACH := 60.0   # how far to the side of a stroke's span it still counts as being over it
# how much of a rival's stroke must show on the screen before it is known for the spell it is
const READ_SHARE := 0.7
# seconds out of sight before a shadow it knew for one is no longer known (see notice_decoys)
const LOSE_TRACK := 1.2
# seconds before it takes in a shot from elsewhere (on top of the time it takes to answer it)
const ATTENTION_LAG := 0.25

# shot instance id -> the time on clock it first came on its screen (see noticed)
var first_seen := {}
# a shadow it takes for a rival, and deals with as if it were them (see notice_decoys)
var lure: Decoy
# decoy instance id -> true when it knows it for a shadow, false when it is fooled
var shadows := {}
# decoy instance id -> seconds it has been out of its sight since it last saw it
var unseen := {}
# rival instance id -> {"wizard", "at" (feet when last seen), "age" (seconds since)}, and "lure"
# when what it sees there is a shadow it takes for them (see look_about, notice_decoys)
var known := {}

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## What it knows of the others, as a person knows it: where each was when it last saw them. A rival
## on its screen and in plain sight is seen
## where they are; one that goes out of sight is thought to be where it was last seen, and is
## forgotten after a while. A brain.scent (Hunter's Mark) shows
## them wherever they are, as it would show a person. The Chant of the Scrying Eye does not: a
## person's window shows someone, but not where they are.
func look_about(delta: float) -> void:
	# (the scent is an arrow: the way to the nearest rival, which it follows to the screen's edge)
	var arrow: Dictionary = HuntersMark.arrow(wizard.get_tree(), wizard) if brain.scent > 0.0 else {}
	var puncher := BrainHeld.puncher_of(wizard)  # an arrow points to them too, as a person's shows
	if arrow.is_empty() and puncher != null:
		var way := puncher.center() - wizard.center()
		arrow = {"wizard": puncher, "way": way.normalized() if way != Vector2.ZERO else Vector2.RIGHT}
	for other: Wizard in SpellTargets.wizards(wizard.get_tree()):
		if other == wizard:
			continue
		var id := other.get_instance_id()
		var scented: bool = not arrow.is_empty() and arrow["wizard"] == other
		var sees := brain.eyes_see(other)
		if (sees or scented) and not (lure != null and lure.caster == other):
			# (how it moves is what it saw it do between its last two looks, not the body's own figure)
			# (only between two looks at the body itself: an arrow's edge point is not the body)
			var before: Dictionary = known.get(id, {})
			var moving: Vector2 = before.get("vel", Vector2.ZERO)
			if sees:
				if before.get("body", false) and before.get("age", 1.0) == 0.0 and delta > 0.0:
					moving = (other.global_position - (before["at"] as Vector2)) / delta
				known[id] = {"wizard": other, "at": other.global_position, "age": 0.0, "vel": moving,
					"body": true}
			else:
				# (what `seen_center` puts back on: the arrow's own point is where it takes their
				# middle to be)
				var middle := _middle(brain.picture.last_form(other))
				known[id] = {"wizard": other, "at": _edge_along(arrow["way"]) - middle,
					"age": 0.0, "vel": moving, "body": false}
		elif known.has(id):
			known[id]["age"] += delta
	for id in known.keys():
		var entry: Dictionary = known[id]
		# (it learns of a death only by seeing the fallen body: `sees_wizard` is false for the dead)
		if (entry["age"] > REMEMBER * brain.memory or not is_instance_valid(entry["wizard"])
				or (entry["wizard"].dead and wizard.eyes.sees_node(entry["wizard"]))):
			known.erase(id)


## Where it thinks its rival stands: where they are when it sees them, where it last saw them, or
## where the shadow it takes for them stands.
func foe_feet() -> Vector2:
	if not is_instance_valid(brain.foe()):
		return wizard.global_position
	return seen_feet(brain.foe())


## Where a rival looks to be standing, to it (see foe_feet).
func seen_feet(other: Wizard) -> Vector2:
	if not is_instance_valid(other):
		return wizard.global_position
	if other == brain.foe() and is_instance_valid(lure) and not lure.is_dead():
		return lure.global_position
	var entry: Dictionary = known.get(other.get_instance_id(), {})
	if entry.is_empty():
		# (one it knows nothing of is not to be found)
		return other.global_position if brain.eyes_see(other) else wizard.global_position
	# (a rival in plain sight is where they are; one the arrow points to is where the arrow leaves
	# the screen)
	var in_view: bool = entry["age"] <= 0.0 and entry.get("body", false)
	return other.global_position if in_view else entry["at"]


## Where a way from the middle of its screen leaves the screen: all an arrow at the edge shows.
func _edge_along(way: Vector2) -> Vector2:
	var view := wizard.eyes.rect()
	var from := wizard.eyes.center()
	var reach := INF
	if absf(way.x) > 0.001:
		reach = minf(reach, ((view.end.x if way.x > 0.0 else view.position.x) - from.x) / way.x)
	if absf(way.y) > 0.001:
		reach = minf(reach, ((view.end.y if way.y > 0.0 else view.position.y) - from.y) / way.y)
	return from + way * maxf(reach, 0.0)


## How a rival moves, as it saw them go between its last two looks (what it last saw, for one out of
## sight).
func seen_velocity(other: Wizard) -> Vector2:
	return known.get(other.get_instance_id(), {}).get("vel", Vector2.ZERO)


## Whether a rival stands on something, as far as it can see: a body in plain view is looked at, and
## a shadow, or one out of its sight, is taken to be standing.
func looks_grounded(other: Wizard) -> bool:
	if is_lure(other) or not brain.eyes_see(other):
		return true
	return WizardNet.stands(other)


## Whether what it takes for this rival is a shadow of them: nothing of their own body shows on it.
func is_lure(other: Wizard) -> bool:
	return is_instance_valid(lure) and lure.caster == other


## The middle of a rival's body, where it thinks they stand.
func seen_center(other: Wizard) -> Vector2:
	return seen_feet(other) + _middle(brain.picture.form_of_rival(other))


## How far over the feet the middle of a body of this form is.
static func _middle(form: String) -> Vector2:
	return Vector2(0.0, -FormBody.height(form) * 0.5)


## A Decoy looks like any wizard to everyone but its caster. It takes one for its caster unless it
## saw it come out of nothing, or it is its own;
## the nearest figure it sees, real or shadow, is the one it deals with. A shadow that wears through
## is known for what it was.
## A shadow it watched appear is known for one only while it keeps it in view: a person who looks
## away, or loses it behind a wall, for more than a moment can
## no longer say which figure is the shadow and which the wizard (owner, 2026-11-24: the AI told the
## decoy from the caster far too easily).
func notice_decoys(delta: float) -> void:
	if lure != null and (not is_instance_valid(lure) or lure.is_dead()):
		lure = null
	var nearest_gap := INF
	for id in known:
		if known[id]["age"] <= 0.0:
			nearest_gap = minf(nearest_gap, wizard.global_position.distance_to(known[id]["at"]))
	var best: Decoy = null
	for node in wizard.get_tree().get_nodes_in_group("decoys"):
		var decoy := node as Decoy
		if decoy.is_dead() or not is_instance_valid(decoy.caster) or decoy.caster == wizard:
			continue
		var id := decoy.get_instance_id()
		var seen := wizard.eyes.sees_body(decoy)
		if seen and not shadows.has(id):
			shadows[id] = decoy.age() < 0.4  # it watched it come: it knows it for a shadow
		if seen:
			unseen[id] = 0.0
		else:
			unseen[id] = unseen.get(id, 0.0) + delta
			if shadows.get(id, false) and unseen[id] > LOSE_TRACK:
				shadows[id] = false  # it looked away too long: now it cannot tell which one is the shadow
		if not seen or shadows.get(id, true):
			continue
		var gap := wizard.global_position.distance_to(decoy.global_position)
		# (while it is taken in, its caster is not among those it knows of: they are looked for here)
		if (brain.eyes_see(decoy.caster)
				and wizard.global_position.distance_to(decoy.caster.global_position) <= gap):
			continue
		if gap < nearest_gap:
			nearest_gap = gap
			best = decoy
	lure = best
	if lure != null:
		known[lure.caster.get_instance_id()] = {"wizard": lure.caster, "at": lure.global_position,
			"age": 0.0, "lure": true}
	if shadows.size() > 64:
		shadows.clear()
		unseen.clear()


## The nearest of the other wizards it knows of (sees, or saw a little while ago), or null when it
## knows of none.
func nearest_foe() -> Wizard:
	var best: Wizard = null
	var best_gap := INF
	for id in known:
		var entry: Dictionary = known[id]
		var gap: float = wizard.global_position.distance_to(entry["at"])
		if gap < best_gap:
			best = entry["wizard"]
			best_gap = gap
	return best


## Attention: a person watches the rival they are fighting, and takes in what comes from elsewhere a
## moment late. A shot from the side of its rival is
## seen at once; one from anywhere else only after it has been on the screen a little while.
func noticed(node: Node2D) -> bool:
	var id := node.get_instance_id()
	if not first_seen.has(id):
		first_seen[id] = brain.clock
		if first_seen.size() > 64:
			first_seen.clear()
			first_seen[id] = brain.clock
	if not is_instance_valid(brain.foe()):
		return true  # nothing holds its eye: it sees what comes
	var to_foe := seen_center(brain.foe()) - wizard.center()
	var to_shot := node.global_position - wizard.center()
	if to_foe.length() < 1.0 or absf(to_foe.angle_to(to_shot)) < ATTENTION_CONE:
		return true
	return brain.clock - float(first_seen[id]) >= ATTENTION_LAG


