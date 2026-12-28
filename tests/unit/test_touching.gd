extends CreatureStage

## Touching: a shape meets a body's hitbox where it is, whatever body it is: a wizard's capsule, a
## big creature's box, the eagle's, one that is frozen or turned about.

const BY := 1.0  # how far into or clear of an edge


## Asks with a small circle just inside and just outside each edge of the body's hitbox, level with
## its middle for the sides and over and under its middle for the ends.
func _ask_each_edge(body: CollisionObject2D, what: String) -> void:
	var hitbox := Touching.of(body)
	assert_true(hitbox.bounds.has_area(), "%s has a hitbox" % what)
	var box := hitbox.bounds
	var r := 3.0
	var dot := CircleShape2D.new()
	dot.radius = r
	var edges := {
		"left": [Vector2(box.position.x, box.get_center().y), Vector2.LEFT],
		"right": [Vector2(box.end.x, box.get_center().y), Vector2.RIGHT],
		"top": [Vector2(box.get_center().x, box.position.y), Vector2.UP],
		"bottom": [Vector2(box.get_center().x, box.end.y), Vector2.DOWN],
	}
	for edge: String in edges:
		var at: Vector2 = edges[edge][0]
		var out: Vector2 = edges[edge][1]
		for gap: float in [-BY, BY]:
			var place := Transform2D(0.0, at + out * (r + gap))
			assert_eq(Touching.touches(dot, place, body), gap < 0.0,
				"%s, %s edge, %d px %s" % [what, edge, int(BY), "in" if gap < 0.0 else "out"])
			assert_eq(hitbox.meets_circle(place.origin, r), gap < 0.0, "%s, %s edge, as a drop" % [what,
				edge])


func test_a_wizard_a_giant_and_the_eagle() -> void:
	var wizard := _wizard(Vector2(0.0, -300.0))
	var giant := _mob("giant", Vector2(300.0, -300.0))
	var eagle: Mob = (load(Eagle.SCENE) as PackedScene).instantiate()
	eagle.caster = _lab.player
	eagle.position = _spot + Vector2(-300.0, -300.0)
	_lab.add_child(eagle)
	for body: Node2D in [giant, eagle]:
		body.set_physics_process(false)
	await wait_physics_frames(1)
	_ask_each_edge(wizard, "a wizard")
	_ask_each_edge(giant, "a giant")
	_ask_each_edge(eagle, "the eagle")
	wizard.free()
	giant.free()
	eagle.free()


func test_a_body_frozen_or_turned_about() -> void:
	var mob := _mob("knight", Vector2(0.0, -300.0))
	mob.set_physics_process(false)
	var wizard := _wizard(Vector2(300.0, -300.0))
	await wait_physics_frames(1)
	mob.freeze(4.0)
	wizard.freeze(4.0)
	wizard.scale.x = -1.0
	wizard.facing = -1.0
	await wait_physics_frames(1)
	_ask_each_edge(mob, "a frozen knight")
	_ask_each_edge(wizard, "a frozen wizard turned about")
	mob.free()
	wizard.free()


## A shape moving along its way meets what lies on it, and not what lies beside it.
func test_a_shape_swept_along() -> void:
	var wizard := _wizard(Vector2(0.0, -300.0))
	var dot := CircleShape2D.new()
	dot.radius = 3.0
	var from := wizard.center() + Vector2(-100.0, 0.0)
	var motion := Vector2(200.0, 0.0)
	assert_true(Touching.sweeps(dot, Transform2D(0.0, from), motion, wizard))
	assert_false(Touching.sweeps(dot, Transform2D(0.0, from + Vector2(0.0, -41.0)), motion, wizard))
	wizard.free()


## Stonefall's landing and a lava ball's splash hurt whoever their circle touches.
func test_hurt_within_is_by_the_hitbox() -> void:
	var wizard := _wizard(Vector2(0.0, -300.0))
	var had := wizard.stamina
	var radius := 30.0
	var over := wizard.global_position + Vector2(0.0, -74.0 - radius)
	assert_eq(SpellTargets.hurt_within(_lab.get_tree(), over + Vector2(0.0, -1.0), radius, 5, "Earth"),
		0, "1 px over the head")
	assert_eq(SpellTargets.hurt_within(_lab.get_tree(), over + Vector2(0.0, 1.0), radius, 5, "Earth"),
		1, "1 px into it")
	assert_lt(wizard.stamina, had)
	wizard.free()


## The points the AI asks about are over the feet: every one a wizard could be touched from says so.
func test_would_touch_where_a_standing_wizard_would_be() -> void:
	var dot := CircleShape2D.new()
	dot.radius = 5.0
	var place := Transform2D(0.0, _spot + Vector2(0.0, -300.0))
	var wizard := _wizard(Vector2.ZERO)
	for off: Vector2 in [Vector2(16, 37), Vector2(-16, 37), Vector2(0, 78), Vector2(0, -4),
			Vector2(18, 37), Vector2(0, 80), Vector2(0, -6)]:
		wizard.global_position = place.origin + off
		var touched := Touching.touches(dot, place, wizard)
		for up: float in [SupposedWizard.ASKED_LOW, SupposedWizard.ASKED_HIGH]:
			var point := wizard.global_position + Vector2(0.0, -up)
			if touched:
				assert_true(SupposedWizard.would_touch(dot, place, point), "touched at %s" % off)
				assert_true(SupposedWizard.asked_box(place * dot.get_rect()).grow(0.01).has_point(point),
					"in the box, at %s" % off)
	assert_false(SupposedWizard.would_touch(dot, place, place.origin + Vector2(30.0, 30.0)),
		"well clear")
	wizard.free()


## A wizard's hitbox stood at a place (the planner's leaps, the AI's blows) answers as the wizard's
## own does, at the edges of an Updraft's column.
func test_a_hitbox_stood_at_a_place_answers_as_the_wizard_does() -> void:
	var wizard := _wizard(Vector2(0.0, -300.0))
	var column := Touching.column(_spot + Vector2(0.0, -300.0), 70.0, 520.0)
	await wait_physics_frames(1)
	for off: Vector2 in [Vector2(46, 0), Vector2(48, 0), Vector2(-46, 0), Vector2(-48, 0),
			Vector2(0, 73), Vector2(0, 75), Vector2(0, -521), Vector2(0, -519)]:
		wizard.global_position = _spot + Vector2(0.0, -300.0) + off
		var own := Touching.of(wizard)
		assert_eq(SupposedWizard.stood_in(wizard.global_position, column), own.meets_box(column),
			"at %s" % off)
		assert_eq(SupposedWizard.wizard_at(wizard.global_position).meets_box(column),
			own.meets_box(column))
		assert_eq(own.meets_box(column), off in [Vector2(46, 0), Vector2(-46, 0), Vector2(0, 73),
			Vector2(0, -519)], "%s from the foot" % off)
	wizard.free()


## The planner forgets a column only when its body has left it, as the real one holds a wizard until
## their hitbox is out of it.
func test_the_planner_keeps_a_column_until_its_body_is_out_of_it() -> void:
	var foot := _spot + Vector2(0.0, -300.0)
	var wizard := _wizard(Vector2.ZERO)
	for wide: float in [70.0, 46.0]:
		for side: float in [1.0, -1.0]:
			for past: float in [6.0, 14.0]:
				var body := MoveBody.new()
				body.at = foot + Vector2(side * (wide * 0.5 + past), 0.0)
				body.lifts = [{"at": foot, "lift": {"wide": wide, "high": 520.0}}]
				body.jets = [{"at": foot, "to": INF, "throw": {"wide": wide, "high": 190.0}}]
				body.leave_behind(side)
				wizard.global_position = body.at
				var held := Touching.of(wizard).meets_box(Touching.column(foot, wide, 520.0))
				assert_eq(held, past < 12.0)
				assert_eq(body.lifts.size() == 1, held, "lift, %d px past the side" % past)
				assert_eq(body.jets.size() == 1, held, "jet, %d px past the side" % past)
	wizard.free()
