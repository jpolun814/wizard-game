class_name Motion
extends RefCounted

## The laws of how a spell moves a body, one for each way it can (docs/handoff/24_spell_terms.md).
## The numbers are in the spell's own data (`Spell.parts`). The game moves the
## body by these, and the AI works out where a spell would take it by these too, so the two cannot
## disagree: nothing here knows one spell from another.


## The effect of this kind that a spell has (`drive`, `lift`, `throw`...), with where and when its
## part acts, or nothing.
static func of(spell_name: String, term: String) -> Dictionary:
	return SpellData.spells[spell_name].effect_of(term)


## One number of an effect of a spell.
static func number(spell_name: String, term: String, key: String) -> float:
	return float(of(spell_name, term)[key])


## The effect of this kind at a spell's `level`: the same as `of`, with the numbers the level grows
## (see `Spell.parts_at`). Level 1 gives what `of` gives.
static func of_level(spell_name: String, term: String, level: int) -> Dictionary:
	return Spell.among(SpellData.spells[spell_name].parts_at(level), term)


## One number of an effect of a spell at its `level` (see `of_level`).
static func number_level(spell_name: String, term: String, key: String, level: int) -> float:
	return float(of_level(spell_name, term, level)[key])


## drive: how fast it takes the body along at this many seconds since it began. It is at `speed` all
## the while, or, where it `grows`, climbs to that by its end.
static func drive_speed(drive: Dictionary, since: float) -> float:
	var share := clampf(since / float(drive["for"]), 0.0, 1.0)
	return float(drive["speed"]) * pow(share, float(drive.get("grows", 0.0)))


## lift: the speed up and down of a body in it, a moment later (up is below 0).
static func lifted(lift: Dictionary, velocity_y: float, delta: float) -> float:
	return maxf(velocity_y - float(lift["pull"]) * delta, -float(lift["speed"]))


## carry: how far along a stroke this long it takes the body at once.
static func carried(carry: Dictionary, length: float) -> float:
	return minf(length, float(carry["most"]))


## throw: the shove it gives, along a way (a unit vector). `who` picks the speed for a kind of body
## that is thrown differently ("creatures", "things"), where the spell has one.
static func thrown(throw: Dictionary, along: Vector2, who := "speed") -> Vector2:
	return along * float(throw.get(who, throw["speed"]))


## pull, toward the middle of a hole: how hard, this far from it. Fiercest close in, and nothing at
## `reach` or past it.
static func drawn_in(strength: float, reach: float, distance: float) -> float:
	return strength * pow(maxf(1.0 - distance / reach, 0.0), 3.0)


## The seconds of its own walk that a pull takes from a body in `seconds` of it, at a walking pace.
## A pull adds to the body's shove, which dies away by SHOVE_SHED each second (see Wizard.pull): so
## each tick's pull drags it that once, and only what is more than that builds up. Once it is
## dragged as fast as it walks, the whole of its pace is gone.
static func pace_lost(pull: float, pace: float, seconds: float) -> float:
	var drag := pull / float(Engine.physics_ticks_per_second)
	if drag >= pace:
		return seconds
	var builds := maxf(pull - Wizard.SHOVE_SHED, 0.0)
	var rising := minf(seconds, (pace - drag) / builds) if builds > 0.0 else seconds
	return (drag * rising + 0.5 * builds * rising * rising) / pace + (seconds - rising)


## The seconds a body takes to fall to the bottom of a pit this deep and jump out of it: without end
## where a jump does not rise that far.
static func pit_seconds(depth: float, gravity: float) -> float:
	var up := -Wizard.JUMP_VELOCITY
	var left := up * up - 2.0 * gravity * depth  # the square of its speed as it clears the lip
	if left < 0.0:
		return INF
	return sqrt(2.0 * depth / gravity) + (up - sqrt(left)) / gravity


# --- how a wizard's body moves by itself
# ----------------------------------------------------------------------------------

## The speed down of a body in the air, a moment later, where it falls no faster than `most`.
static func fallen(velocity_y: float, gravity: float, delta: float, most := INF) -> float:
	return minf(velocity_y + gravity * delta, most) if velocity_y <= most else most


## The sideways speed of a body in the air whose keys ask for `wanted`. In a jump of its own it
## steers as freely as on the ground; once thrown or pulled the keys only add to the
## speed it has, up to a share of a walking pace.
static func steered(air_vx: float, wanted: float, launched: bool, delta: float) -> float:
	if not launched:
		return move_toward(air_vx, wanted, Wizard.AIR_OWN_ACCEL * delta)
	var reach := wanted * Wizard.AIR_STEER
	if wanted != 0.0 and air_vx * signf(wanted) < absf(reach):
		return move_toward(air_vx, reach, Wizard.AIR_ACCEL * delta)
	return air_vx


## What is left of a shove a moment later: on the ground it dies away at once, in the air there is
## little to stop it.
static func shed(shove: Vector2, in_air: bool, delta: float) -> Vector2:
	return Vector2(move_toward(shove.x, 0.0,
		(Wizard.AIR_DRAG if in_air else Wizard.SHOVE_SHED) * delta),
		move_toward(shove.y, 0.0, Wizard.SHOVE_SHED * delta))
