extends CreatureStage

## Eldritch Blast and Jolt strike what their picture meets (#366): a straight band from the staff to
## the first stone, as thick as the solid part of the picture. The first body it meets is struck,
## with its head, its feet or its side, and the picture ends there.

const INTO := 2.0
# the wizard's hitbox, as scenes/wizard_hitbox.tscn has it
const HALF_WIDE := 12.0
const TALL := 74.0
# the solid rows of beam_segments.png and of bolt_segments.png
const THICK := {"Eldritch Blast": 12.0, "Jolt": 5.0}
const SHEETS := {"Eldritch Blast": BoltLine.BEAMS, "Jolt": BoltLine.BOLTS}
const HIGH := Vector2(-100.0, -400.0)  # where the beams start, clear of the floor and the room


## Casts from a point and returns where the far end of the new pieces of the picture is, measured
## along the way from the start (0 when nothing was drawn).
func _cast(spell: String, from: Vector2, aim: float, level := 1, caster: Wizard = null) -> float:
	var before := _pieces(spell)
	var cast: Node2D = EldritchBlast.new() if spell == "Eldritch Blast" else Jolt.new()
	cast.set("caster", caster if caster != null else _lab.player)
	cast.set("aim", aim)
	cast.set("level", level)
	cast.position = from
	_lab.add_child(cast)
	var way := Vector2.from_angle(aim)
	var far := 0.0
	for piece: Sprite2D in _pieces(spell):
		if not piece in before:
			var end := piece.global_position + Vector2.from_angle(piece.rotation) * 24.0 * piece.scale.x
			far = maxf(far, (end - from).dot(way))
	cast.free()
	return far


func _pieces(spell: String) -> Array:
	return _lab.find_children("*", "Sprite2D", false, false).filter(func(sprite: Sprite2D) -> bool:
		var cut := sprite.texture as AtlasTexture
		return cut != null and cut.atlas == SHEETS[spell])


func _lost(who: Wizard) -> float:
	return Wizard.MAX_STAMINA - who.max_stamina + who.max_stamina - who.stamina


func _at(feet: Vector2) -> Wizard:
	var who := _wizard(Vector2.ZERO)
	who.global_position = feet
	return who


## The head and the feet against a level beam, both sides against one that goes straight down.
func _ask_edges(spell: String, level: int) -> void:
	var from := _spot + HIGH
	var half: float = THICK[spell] * 0.5
	for gap: float in [-INTO, INTO]:
		var places := {
			"head": [from + Vector2(200.0, half + TALL + gap), 0.0],
			"feet": [from + Vector2(200.0, -half - gap), 0.0],
			"right side": [from + Vector2(half + HALF_WIDE + gap, 250.0), PI * 0.5],
			"left side": [from + Vector2(-half - HALF_WIDE - gap, 250.0), PI * 0.5],
		}
		for place: String in places:
			var who := _at(places[place][0])
			_cast(spell, from, places[place][1], level)
			assert_eq(_lost(who) > 0.0, gap < 0.0, "%s level %d: %s %d px %s" % [spell, level, place,
				int(INTO), "into the picture" if gap < 0.0 else "clear of it"])
			who.free()


func test_struck_by_the_head_the_feet_and_the_side() -> void:
	for spell: String in THICK:
		for level: int in [1, 3]:
			_ask_edges(spell, level)
			await wait_physics_frames(1)


## A level grows the harm and not the picture, and the data the AI reads says the picture's size.
func test_the_levels_grow_the_harm_and_not_the_shape() -> void:
	var from := _spot + HIGH
	for spell: String in THICK:
		var data: Spell = SpellData.spells[spell]
		var harms: Array[float] = []
		for level: int in [1, 3]:
			assert_eq(float(data.strikes_at(level)["half"]), THICK[spell] * 0.5, spell + " half")
			var who := _at(from + Vector2(200.0, TALL * 0.5))
			_cast(spell, from, 0.0, level)
			harms.append(_lost(who))
			who.free()
			await wait_physics_frames(1)
		assert_gt(harms[1], harms[0], spell + " harm at level 3")


func test_the_picture_ends_at_the_body_it_strikes() -> void:
	var from := _spot + HIGH
	for spell: String in THICK:
		var who := _at(from + Vector2(200.0, TALL * 0.5))
		var far := _cast(spell, from, 0.0)
		assert_almost_eq(far, 200.0 - HALF_WIDE, 1.0, spell + " ends at the near side")
		who.free()
		await wait_physics_frames(1)


## The first body it meets, though the middle of another is nearer.
func test_the_first_body_met_is_the_one_struck() -> void:
	var from := _spot + HIGH
	for spell: String in THICK:
		var giant := _mob("giant", HIGH)
		giant.set_physics_process(false)
		giant.spawn_left = 0.0
		await wait_physics_frames(1)
		var box := Touching.of(giant).bounds
		giant.global_position += from + Vector2(180.0, 0.0) - Vector2(box.position.x,
			box.get_center().y)
		var who := _at(from + Vector2(200.0, TALL * 0.5))
		assert_gt(Touching.of(giant).bounds.get_center().x, who.global_position.x,
			"its middle is farther")
		var had := giant.hp
		_cast(spell, from, 0.0)
		assert_lt(giant.hp, had, spell + " strikes the one in front")
		assert_eq(_lost(who), 0.0, spell + " spares the one behind")
		who.free()
		giant.free()
		await wait_physics_frames(1)


func test_stone_in_front_shields() -> void:
	var from := _spot + Vector2(-100.0, -40.0)
	var wall := _wall(Vector2.ZERO)
	await wait_physics_frames(60)  # (it rises)
	for spell: String in THICK:
		var who := _at(from + Vector2(200.0, TALL * 0.5 - 20.0))
		var far := _cast(spell, from, 0.0)
		assert_eq(_lost(who), 0.0, spell + " behind the wall")
		assert_between(far, 40.0, 101.0, spell + " ends at the wall")
		who.free()
	wall.free()


## Whoever stands at the caster's back, over where the beam starts, is spared, as ever.
func test_spares_whoever_is_at_the_casters_back() -> void:
	var caster := _at(_spot + HIGH)
	for spell: String in THICK:
		var behind := _at(caster.global_position + Vector2(-10.0, 0.0))
		var front := _at(caster.global_position + Vector2(200.0, 0.0))
		_cast(spell, caster.center(), 0.0, 1, caster)
		assert_eq(_lost(behind), 0.0, spell + " behind")
		assert_gt(_lost(front), 0.0, spell + " ahead")
		assert_eq(_lost(caster), 0.0, spell + " the caster")
		behind.free()
		front.free()
		await wait_physics_frames(1)
	caster.free()
