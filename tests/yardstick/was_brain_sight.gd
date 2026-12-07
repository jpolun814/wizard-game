class_name WasBrainSight
extends RefCounted

## What an AI wizard knows of the others from what its eyes have shown it: where each was last seen, the shadow it takes for a rival, and the shots it sees
## coming. A person looks at one thing at a time and takes in the rest a moment late, and so does this.

const REMEMBER := 8.0         # seconds a rival gone out of sight is still thought to be where it was last seen
const ATTENTION_CONE := 0.8  # radians either side of the way to its rival that it watches closely
const WARY_SIZE := 110.0   # a stroke this long on the screen is a shape, not a flick
const WARY_REACH := 60.0   # how far to the side of a stroke's span it still counts as being over it
const READ_SHARE := 0.7      # how much of a rival's stroke must show on the screen before it is known for the spell it is
const LOSE_TRACK := 1.2  # seconds out of sight before a shadow it knew for one is no longer known (see notice_decoys)
const ATTENTION_LAG := 0.25 # seconds before it takes in a shot from elsewhere (on top of the time it takes to answer it)

var first_seen := {}             # shot instance id -> the time on clock it first came on its screen (see noticed)
var seen_shots := {}
var lure: Decoy                 # a shadow it takes for a rival, and deals with as if it were them (see notice_decoys)
var shadows := {}                # decoy instance id -> true when it knows it for a shadow, false when it is fooled
var unseen := {}                # decoy instance id -> seconds it has been out of its sight since it last saw it
var known := {}                # rival instance id -> {"wizard", "at" (feet when last seen), "age" (seconds since)} (see look_about)

var brain: WasWizardBrain
var wizard: Wizard


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## What it knows of the others, as a person knows it: where each was when it last saw them. A rival on its screen and in plain sight is seen
## where they are; one that goes out of sight is thought to be where it was last seen, and is forgotten after a while. A brain.scent (Hunter's Mark) shows
## them wherever they are, as it would show a person. The Chant of the Scrying Eye does not: a person's window shows someone, but not where they are.
func look_about(delta: float) -> void:
	for other: Wizard in SpellTargets.wizards(wizard.get_tree()):
		if other == wizard:
			continue
		var id := other.get_instance_id()
		if (brain.eyes_see(other) or brain.scent > 0.0) and not (lure != null and lure.caster == other):
			known[id] = {"wizard": other, "at": other.global_position, "age": 0.0}
		elif known.has(id):
			known[id]["age"] += delta
	for id in known.keys():
		var entry: Dictionary = known[id]
		if entry["age"] > REMEMBER * brain.memory or not is_instance_valid(entry["wizard"]) or (entry["wizard"].dead and brain.eyes_see(entry["wizard"])):  # (it learns of a death only by seeing it)
			known.erase(id)


## Where it thinks its rival stands: where they are when it sees them, where it last saw them, or where the shadow it takes for them stands.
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
	return entry["at"] if entry.get("age", 0.0) > 0.0 else other.global_position


## The middle of a rival's body, where it thinks they stand.
func seen_center(other: Wizard) -> Vector2:
	return seen_feet(other) + WizardShow.center_offset()


## A Decoy looks like any wizard to everyone but its caster. It takes one for its caster unless it saw it come out of nothing, or it is its own;
## the nearest figure it sees, real or shadow, is the one it deals with. A shadow that wears through is known for what it was.
## A shadow it watched appear is known for one only while it keeps it in view: a person who looks away, or loses it behind a wall, for more than a moment can
## no longer say which figure is the shadow and which the wizard (owner, 2026-11-24: the AI told the decoy from the caster far too easily).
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
		var seen := wizard.eyes.sees_point(decoy.center())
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
		if gap < nearest_gap:
			nearest_gap = gap
			best = decoy
	lure = best
	if lure != null:
		known[lure.caster.get_instance_id()] = {"wizard": lure.caster, "at": lure.global_position, "age": 0.0}
	if shadows.size() > 64:
		shadows.clear()
		unseen.clear()


## How many other wizards it sees now within reach of its eyes, and the middle of them (x): a crowd is a place to be out of.
func crowd(reach: float) -> Dictionary:
	var n := 0
	var sum := 0.0
	for id in known:
		var entry: Dictionary = known[id]
		if entry["age"] <= 0.0 and wizard.global_position.distance_to(entry["at"]) < reach:
			n += 1
			sum += entry["at"].x
	return {"n": n, "x": sum / n if n > 0 else wizard.global_position.x}


## The nearest of the other wizards it knows of (sees, or saw a little while ago), or null when it knows of none.
func nearest_foe() -> Wizard:
	var best: Wizard = null
	var best_gap := INF
	for id in known:
		var entry: Dictionary = known[id]
		var gap: float = wizard.global_position.distance_to(entry["at"])
		if brain.profile.after_me(entry["wizard"]) and gap < 800.0:
			gap *= 0.5  # whoever is casting at it is the one it deals with, not just whoever stands nearest
		if gap < best_gap:
			best = entry["wizard"]
			best_gap = gap
	return best


## The spell a rival in view is drawing, read from the trail on the screen once most of it is drawn (a person who knows the shape knows the spell): {"spell",
## "rect", "from", "to", "left" (seconds before it goes off)}, or nothing. Only a spell it knows (it has it in its own book, or has seen this rival cast it) is known by its shape.
func rival_drawing() -> Dictionary:
	var foe := brain.foe()
	if WasBrainProfile.off("read") or not is_instance_valid(foe) or foe.dead or not foe.pen.active() or foe.pen.drawn_share() < READ_SHARE or not wizard.eyes.sees_node(foe):
		return {}
	var mask := SpellData.buttons_of_color(foe.cast_color)
	if mask == 0:
		return {}
	var glimpse := wizard.caster.glimpse(mask, foe.pen.so_far())
	if glimpse.is_empty() or not (brain.knows(glimpse["spell"]) or brain.profile.shown(foe, glimpse["spell"])):
		return {}
	glimpse["left"] = foe.pen.time_left()
	glimpse["id"] = foe.pen.number
	return glimpse


## A stroke a rival is drawing over the place it stands, when the spell is not one it knows: {"rect", "id"}, or nothing. A person who sees a wizard sweep a great shape over their
## head steps out from under it whether or not they know what it is (owner's game, 2026-11-22: three of five wizards were struck by a Spark they stood under while it
## was drawn). It reads only the trail on the screen: its size and where it lies, never what the spell would do. A short flick, or a stroke far to one side, is no threat.
func trail_over_me() -> Dictionary:
	var foe := brain.foe()
	if WasBrainProfile.off("wary") or not is_instance_valid(foe) or foe.dead or not foe.pen.active() or not wizard.eyes.sees_node(foe):
		return {}
	var points := foe.pen.so_far()
	if points.size() < 6:
		return {}
	var box := GestureTemplates.bounds(points)
	if maxf(box.size.x, box.size.y) < WARY_SIZE:
		return {}  # (a flick: a bolt thrown at it is answered when it flies)
	var me := wizard.center()
	if me.x < box.position.x - WARY_REACH or me.x > box.end.x + WARY_REACH or me.y < box.position.y - 260.0 or me.y > box.end.y + 140.0:
		return {}
	return {"rect": box, "id": foe.pen.number}


## A stone falling on it from above, seen coming: {"x"} (where it falls), or nothing. A person who sees a boulder over their head steps aside.
func falling_stone() -> Dictionary:
	for rock in wizard.get_tree().get_nodes_in_group("rocks"):
		if rock is Boulder and rock.linear_velocity.y > 150.0 and wizard.eyes.sees_node(rock):
			var above: float = wizard.center().y - rock.global_position.y
			if above > 20.0 and above < 700.0 and absf(rock.global_position.x - wizard.center().x) < 54.0:
				return {"x": rock.global_position.x}
	return {}


## The nearest of your shots that will hit it soon: {"eta": seconds, "dir": its direction}, or nothing.
func incoming_shot() -> Dictionary:
	var best := {}
	for node in wizard.get_tree().get_nodes_in_group("projectiles"):
		if node.caster == wizard or not wizard.eyes.sees_node(node):
			continue  # (a shot off its screen, or in smoke or the dark, is not seen coming)
		if not noticed(node):
			continue
		var velocity: Vector2 = node.velocity()
		var rel: Vector2 = wizard.center() - node.global_position
		var closing := rel.dot(velocity.normalized())
		if closing <= 0.0:
			continue
		var eta := closing / velocity.length()
		var miss := (rel - velocity.normalized() * closing).length()
		if eta < 0.9 and miss < 28.0 and (best.is_empty() or eta < best["eta"]):
			best = {"eta": eta, "dir": velocity.normalized(), "speed": velocity.length()}
	return best


## Attention: a person watches the rival they are fighting, and takes in what comes from elsewhere a moment late. A shot from the side of its rival is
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


## Counts how many shots you have thrown lately, so it knows when to put up walls.
func track_shots() -> void:
	for node in wizard.get_tree().get_nodes_in_group("projectiles"):
		if node.caster != wizard and not seen_shots.has(node.get_instance_id()) and wizard.eyes.sees_node(node):
			seen_shots[node.get_instance_id()] = true
			brain.pressure += 1.0
	if seen_shots.size() > 64:
		seen_shots.clear()
