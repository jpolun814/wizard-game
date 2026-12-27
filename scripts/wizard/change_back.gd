class_name ChangeBack
extends RefCounted

## Where a wizard stands when a bear's or a golem's body is gone. A bear is lower than a wizard and
## can be where one does not fit: under one end of its box, or nowhere in it, in which case the
## wizard comes out where the bear could have walked to. It is worked out from the rock and the
## body alone, so the same state always gives the same place.

const NEAR := 4.0       # how far apart the places tried in the form's own box are
const UP_DOWN := 48.0   # and how far above and below the feet (a slope, a stair)
const STRIDE := 12.0    # a step of the walk back
const STEP_UP := 33.0   # the walk back climbs a tile and drops two
const DROP := 64.0
const STRIDES := 400    # no tunnel is as long as these

static var _offsets := {}  # form -> the places of its box, nearest first


## Puts a wizard who has just had `from`'s body somewhere their own fits. `stood` is whether that
## body stood on something.
static func place(w: Wizard, from: String, stood: bool) -> void:
	var feet := w.global_position
	var spot := _first(w, feet, _near(from))
	var far := spot == Vector2.INF
	if far:
		spot = _walk_back(w, from)
	if spot == Vector2.INF and w.firm != Vector2.INF and _fits(w, w.firm):
		spot = w.firm
	if spot == Vector2.INF:
		return
	if stood:
		# (down onto what is under it, the ground of a slope or a plank)
		w.global_position = spot + Vector2.UP
		var floor_hit := w.move_and_collide(Vector2(0.0, FormBody.half_width(from)), true)
		w.global_position = spot if floor_hit == null else w.global_position + floor_hit.get_travel()
	else:
		w.global_position = spot
	if far:
		w.velocity = Vector2.ZERO
		w.reset_physics_interpolation()
	# (where the form stood firmly may be too low for the wizard: WizardRescue must not go there)
	if w.firm != Vector2.INF and not _fits(w, w.firm):
		w.firm = Vector2.INF


## The first of the places round `at` where the wizard's body is clear of the rock.
static func _first(w: Wizard, at: Vector2, offsets: Array[Vector2]) -> Vector2:
	for offset in offsets:
		if _fits(w, at + offset):
			return at + offset
	return Vector2.INF


## Whether the wizard's body is clear of the rock with its feet there (a pixel up: feet on the
## ground touch it). The rock is outlines, so this says nothing of a place wholly inside it: ask
## only of places that reach into the open where the form was.
static func _fits(w: Wizard, feet: Vector2) -> bool:
	return _clear(w, "", feet + Vector2.UP)


static func _clear(w: Wizard, form: String, feet: Vector2) -> bool:
	return w.get_world_2d().direct_space_state.intersect_shape(_query(w, form, feet), 1).is_empty()


static func _query(w: Wizard, form: String, feet: Vector2) -> PhysicsShapeQueryParameters2D:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = FormBody.shape(form)
	query.transform = Transform2D(0.0, feet + FormBody.place(form))
	query.collision_mask = FormBody.ROCK
	query.exclude = [w.get_rid()]
	return query


## Every place for the wizard that reaches into the form's box from its feet, nearest first.
static func _near(from: String) -> Array[Vector2]:
	if not _offsets.has(from):
		var out: Array[Vector2] = []
		var side := FormBody.half_width(from) - Wizard.SHAPE_RADIUS
		for i in range(-floori(side / NEAR), floori(side / NEAR) + 1):
			for j in range(-floori(UP_DOWN / NEAR), floori(UP_DOWN / NEAR) + 1):
				out.append(Vector2(i, j) * NEAR)
		out.sort_custom(func(a: Vector2, b: Vector2) -> bool:
				var nearer := a.length_squared() - b.length_squared()
				return nearer < 0.0 if nearer != 0.0 else a < b)
		_offsets[from] = out
	return _offsets[from]


## The form walks on both ways from where it is, a stride at a time, until the wizard fits at its
## middle or at either end: the shortest walk wins. Vector2.INF when neither way leads there.
static func _walk_back(w: Wizard, from: String) -> Vector2:
	var side := FormBody.half_width(from) - Wizard.SHAPE_RADIUS
	var tried: Array[Vector2] = []
	for x: float in [0.0, -side, side]:
		for j in range(0, floori(UP_DOWN / STRIDE) + 1):
			tried.append(Vector2(x, -j * STRIDE))
			tried.append(Vector2(x, j * STRIDE))
	var at: Array[Vector2] = [w.global_position, w.global_position]
	for stride in STRIDES:
		for k in 2:
			if at[k] == Vector2.INF:
				continue
			at[k] = _stride(w, from, at[k], STRIDE if k == 0 else -STRIDE)
			if at[k] == Vector2.INF:
				continue
			var spot := _first(w, at[k], tried)
			if spot != Vector2.INF:
				return spot
		if at[0] == Vector2.INF and at[1] == Vector2.INF:
			break
	return Vector2.INF


## One stride of the form along the ground: up over a step where it has to, and down to what is
## under it. Vector2.INF where it cannot go on.
static func _stride(w: Wizard, from: String, at: Vector2, by: float) -> Vector2:
	var lift := 1.0
	while lift <= STEP_UP:
		var feet := at + Vector2(by, -lift)
		if _clear(w, from, feet):
			var query := _query(w, from, feet)
			query.motion = Vector2(0.0, lift + DROP)
			var fall := w.get_world_2d().direct_space_state.cast_motion(query)[0]
			# (nothing under it within a drop: it goes on level, as over a gap)
			return feet + query.motion * fall if fall < 1.0 else at + Vector2(by, 0.0)
		lift += STRIDE
	return Vector2.INF
