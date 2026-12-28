class_name FormBody
extends RefCounted

## The body of a wizard in another form. A bear and a golem walk and are hit with one fixed shape
## of their own, as big as the solid part of the standing picture (owner, 2026-12-26: a hitbox is
## the shape of what is drawn). One shape for a form, not one for each frame: a body that changed
## with its animation would be pushed into walls, and a hit would hang on a frame the server and a
## replay may not share. It is even about the body's middle line, so turning round beside a wall
## puts nothing into the rock. A form is named "bear" or "golem", and "" is the wizard's own body.

const TOO_BIG := "Too big"  # what is said when a form's body does not fit where the wizard stands
const BEAR := "bear"
const GOLEM := "golem"
const LIFT_STEP := 4.0      # how finely a place over the floor is looked for, in pixels
const ROCK := 1             # what a body cannot be in: a platform is passed through from below

# how wide and high the solid part of each form's standing picture is, even about the middle: held
# to the art by a test (tests/form_pictures.gd). The art is not read as the game plays: loading it
# held a match up the first time anyone asked
const SIZES := {BEAR: Vector2(96.0, 61.0), GOLEM: Vector2(89.0, 105.0)}

static var _shapes := {}  # form -> its shape, shared by all who have it and never resized
static var _asked := {}   # form -> `asked`'s answer


## Which body a wizard has now. A golem has its own once it is seen to have risen.
static func of(w: Wizard) -> String:
	if w.bear.on:
		return BEAR
	return GOLEM if w.golem.risen() else ""


## The body a row of the AI's picture shows (see BrainPicture.body_of): as `of` had it when it was
## seen, so a golem still rising has a wizard's ("stone" is its armor, which it has at once).
static func shown(row: Dictionary) -> String:
	return row.get("form", "")


## Width and height of a form's body.
static func size(form: String) -> Vector2:
	if form == "":
		return Vector2(Wizard.SHAPE_RADIUS * 2.0, Wizard.SHAPE_HEIGHT)
	return SIZES[form]


## How far up a wizard's picture reaches from the feet: its head and its middle go by this.
static func height(form: String) -> float:
	return Wizard.BODY_HEIGHT if form == "" else size(form).y


static func half_width(form: String) -> float:
	return size(form).x * 0.5


## How much farther to each side than a wizard's body a form's reaches.
static func wider(form: String) -> float:
	return half_width(form) - Wizard.SHAPE_RADIUS


## Half the width the AI's sums give the body in a row of its picture: `plain` for a wizard, and a
## bear or a golem wider by what its hitbox is.
static func half_of(row: Dictionary, plain: float) -> float:
	return plain + wider(shown(row))


## Where a thing over an area is asked about for a body of this form, besides where it is asked for
## a wizard's (as offsets; none for a wizard): points no farther apart than a wizard is wide, from
## one side of the body to the other, and the same again higher up for one that is taller.
static func asked(form: String) -> PackedVector2Array:
	if not _asked.has(form):
		var out := PackedVector2Array()
		var wide := wider(form)
		if wide > 0.0:
			var steps := ceili(wide / Wizard.SHAPE_RADIUS)
			var over := maxf(height(form) - Wizard.BODY_HEIGHT, 0.0)
			for up: float in ([0.0, -over] if over > 0.0 else [0.0]):
				for k in steps + 1:
					out.append(Vector2(wide * (2.0 * k / steps - 1.0), up))
		_asked[form] = out
	return _asked[form]


static func shape(form: String) -> Shape2D:
	if form == "":
		return SupposedWizard.standing_shape()
	if not _shapes.has(form):
		_shapes[form] = WalkerShape.of(size(form))
	return _shapes[form]


## Where a form's shape lies from the feet.
static func place(form: String) -> Vector2:
	return Vector2(0.0, -size(form).y * 0.5)


## Gives the wizard the shape of the body it has now. Every change of form comes through here, on
## every machine and in a replay. The shape is swapped, never resized: it is shared.
static func fit(w: Wizard) -> void:
	if w.barrier != null:
		w.barrier.fit(w)
	var hitbox := w.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if hitbox == null:
		return
	var form := of(w)
	var wanted := shape(form)
	if hitbox.shape != wanted:
		hitbox.shape = wanted
		hitbox.position = place(form)


## The wizard is smaller again, and is put where they fit (see ChangeBack): only by the machine
## that drives them, as the others are told where they are.
static func shrink(w: Wizard, from: String) -> void:
	w.shrinking = ""
	var stood := w.is_on_floor()
	fit(w)
	if from != "" and of(w) == "" and not w.is_likeness() and w.is_inside_tree():
		ChangeBack.place(w, from, stood)


## `shrink` once the physics callbacks of this moment are over: at the wizard's next tick
## (`settle`), so that no tick is played with the old body, or else when the frame's calls run.
static func shrink_later(w: Wizard, from: String) -> void:
	w.shrinking = from
	_settle_if_here.call_deferred(w)


## Does a shrink that is waiting.
static func settle(w: Wizard) -> void:
	if w.shrinking != "":
		shrink(w, w.shrinking)


# (no type: a wizard freed meanwhile must reach the check, and a typed argument refuses it as an
# error before that)
static func _settle_if_here(thing) -> void:
	if is_instance_valid(thing):
		settle(thing)


## Where the wizard's feet would be with this form's body: where they are, up where a wide foot
## meets a slope or a stair, or, where no height there will do, shifted off a wall by the difference
## of the half widths; and set down again on what is under it. It must be a place the body it has
## now can move to. Vector2.INF when the body fits nowhere there.
static func room(w: Wizard, form: String) -> Vector2:
	if not w.is_inside_tree():
		return w.global_position
	var aside := maxf(half_width(form) - half_width(of(w)), 0.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape(form)
	query.collision_mask = ROCK
	query.exclude = [w.get_rid()]
	var space := w.get_world_2d().direct_space_state
	for side: float in [0.0, -aside, aside]:
		# (on a slope of 45 degrees a foot rests on its corner, half its width over the middle's floor)
		var lift := 1.0
		while lift <= half_width(form) + LIFT_STEP:
			var by := Vector2(side, -lift)
			query.transform = Transform2D(0.0, w.global_position + by + place(form))
			if space.intersect_shape(query, 1).is_empty() and _reaches(w, by):
				query.motion = Vector2(0.0, lift)
				return w.global_position + by + query.motion * space.cast_motion(query)[0]
			lift += LIFT_STEP
	return Vector2.INF


## Whether there is room for a form where the wizard stands. A brain asks at every look, so the
## answer is kept for the tick and the place.
static func fits(w: Wizard, form: String) -> bool:
	var asked := [Engine.get_physics_frames(), w.global_position, of(w)]
	var key := StringName("room_" + form)
	if not w.has_meta(key) or w.get_meta(key)[0] != asked:
		w.set_meta(key, [asked, room(w, form) != Vector2.INF])
	return w.get_meta(key)[1]


## Whether the body as it is now can get from where it is to `by` from there, up and then across:
## the ground is outlines, so a body merely put somewhere could be put through a floor or a wall.
static func _reaches(w: Wizard, by: Vector2) -> bool:
	var up := Vector2(0.0, by.y)
	return (not w.test_move(w.global_transform, up)
		and not w.test_move(w.global_transform.translated(up), Vector2(by.x, 0.0)))
