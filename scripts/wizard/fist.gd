class_name Fist
extends RefCounted

## What a blow of the body reaches (a punch, a bear's claws, a golem's fists): the shape of the
## frame that strikes (`Drawn`), laid at the striker's feet the way they face. It meets whoever's
## hitbox it touches, seen or not, and it ends at the first stone, asked from the striker's middle
## forward as a beam asks it (`Beam.to_stone`): what is drawn behind them stays.
## Each blow says what its picture is (`Punch.blow`, `WildShape.blow`, `GolemForm.blow`), and
## whoever weighs a blow asks here with the same.


## Whether a blow of one who stands at `feet`, turned to `facing` (1 or -1), meets a hitbox. `form`
## is the body the striker has (see FormBody).
static func meets(world: World2D, feet: Vector2, facing: float, blow: Drawn,
	hitbox: Touching, form := "") -> bool:
	var at := Transform2D(0.0, feet)
	if not blow.meets(hitbox, at):
		return false
	var middle := SupposedWizard.wizard_at(feet, form).bounds.get_center()
	var reach := maxf(-blow.bounds.position.x, blow.bounds.end.x)
	var open := Beam.to_stone(world, middle, Vector2(facing, 0.0), reach)
	# (stone against the striker: what is drawn there is still where their own body is)
	return open >= reach or blow.cut(maxf(open, 1.0), facing).meets(hitbox, at)


## Everyone but the striker whom their blow meets, the way their body is turned.
static func struck(by: Wizard, blow: Drawn) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var world := by.get_world_2d()
	var way := WizardStance.turned(by)
	for body: Node2D in SpellTargets.all(by.get_tree()):
		if body != by and meets(world, by.global_position, way, blow, Touching.of(body),
				FormBody.of(by)):
			out.append(body)
	return out
