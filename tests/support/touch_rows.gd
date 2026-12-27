class_name TouchRows
extends CreatureStage

## Rows of "a blow lands where the picture meets the body's hitbox" (#366): each says how far its
## picture reaches from a middle, how it is put there and how it strikes. A wizard is stood with its
## head, its feet and its side 2 px into the picture, where the blow lands, and 2 px clear of it,
## where it does not.

const INTO := 2.0
# the wizard's hitbox, as scenes/wizard_hitbox.tscn has it
const HALF_WIDE := 12.0
const TALL := 74.0
# the heights above the feet that the AI asks a danger at (BrainThreat.hazard_at, lava_beyond)
const ASKED := [10.0, 6.0]

var _extras: Array[Node] = []


## Sends a row's effect to a middle and lets it strike `who`; true when the blow landed.
## `reach` is the picture's: left, right, up and down from the middle.
func _struck(row: Dictionary, middle: Vector2, who: Wizard) -> bool:
	var effect: Variant = (row["make"] as Callable).call(middle, who)
	var lost := who.max_stamina + who.stamina
	(row["strike"] as Callable).call(effect, middle, who)
	var landed: bool = (who.dead or who.max_stamina + who.stamina < lost
		or (row.get("pushes", false) and who.shove != Vector2.ZERO))
	if row.has("landed"):  # (what it does is no harm: the row says how it is seen)
		landed = (row["landed"] as Callable).call(effect, who)
	if landed and row.get("danger", false):
		# (what would touch a standing wizard is danger to the AI, asked where it asks)
		for up: float in ASKED:
			assert_true(effect.danger_at(who.global_position + Vector2(0.0, -up)),
				"%s: danger %d px over the feet of one it touches, %s from its middle"
					% [row["name"], up, who.global_position - middle])
	if effect is Node and is_instance_valid(effect):
		(effect as Node).free()
	for extra: Node in _extras:  # (a striker, a caster)
		extra.free()
	_extras.clear()
	return landed


## The wizards a row's effect is struck by: freed with it.
func _striker(at_feet: Vector2) -> Wizard:
	var striker := _wizard(Vector2.ZERO)
	striker.global_position = at_feet
	_extras.append(striker)
	return striker


## Every row, at the head, the feet and the side.
func _ask(row: Dictionary) -> void:
	var middle := _spot + Vector2(0.0, -400.0)
	var reach: Rect2 = row["reach"]
	for gap: float in [-INTO, INTO]:
		# (the picture over the head, under the feet, and to either side of the body's middle)
		var feet := {
			"head": middle + Vector2(0.0, reach.end.y + TALL + gap),
			"feet": middle + Vector2(0.0, reach.position.y - gap),
			"right side": middle + Vector2(reach.end.x + HALF_WIDE + gap, TALL * 0.5),
			"left side": middle + Vector2(reach.position.x - HALF_WIDE - gap, TALL * 0.5),
		}
		for place: String in feet:
			if place in row.get("not", []):
				continue
			var who := _wizard(Vector2.ZERO)
			who.global_position = feet[place]
			assert_eq(_struck(row, middle, who), gap < 0.0, "%s: %s %d px %s" % [row["name"], place,
				int(INTO), "into the picture" if gap < 0.0 else "clear of it"])
			who.free()


func _asked(rows: Array[Dictionary]) -> void:
	for row in rows:
		_ask(row)
		await wait_physics_frames(1)


static func _box(half_wide: float, up: float, down := -1.0, right := -1.0) -> Rect2:
	var below := up if down < 0.0 else down
	var past := half_wide if right < 0.0 else right
	return Rect2(-half_wide, -up, half_wide + past, up + below)


## A node of a spell, in the world and standing still.
func _still(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	return node
