class_name Familiar
extends CharacterBody2D

## A familiar: the elemental spirit a wizard bonded with from a bell (33_familiars.md). It follows
## its wizard about, one body per wizard whose ledger has a familiar (`Familiar.keep`). Walkers
## (badger, mandrake) run after it on the ground and never jump, and
## a rise of one tile they step up. Floaters (drake, jelly, sylph, raven, corpse candle, and every
## familiar in the sky) hover beside it and pass through the ground. A familiar is nothing a spell
## can hit: it is in no danger group, so nothing hurts, pushes or puts it out, and it is not a
## wizard.

const BEHIND := 40.0        # px behind the wizard it waits
const FLOAT_HEIGHT := 34.0  # px above the wizard's feet, for a floater
const TELEPORT_FAR := 430.0 # half a screen: farther than this, it is put beside its wizard at once
const STEP_UP := 32.0       # one tile: the most a walker rises to get over a step
const WALK_FPS := 14.0
const STAND_FPS := 8.0
const EASE := 6.0           # how quickly a floater eases to its place (per second, exponential)
const FRAME := Vector2i(56, 52)
const FRAMES := 12
const FLOAT_BOB := 2.0      # px gentle hover bob for floaters (rounded for crisp pixels)
const LIGHT_REACH := 220.0  # px, the light a familiar gives off when it gives off one

# the strip (8 frames, 48x40, facing right) of each school's spirit, and whether it floats
const PICTURE := {
	"Fire": preload("res://art/familiars/fire_drake.png"),
	"Water": preload("res://art/familiars/water_jelly.png"),
	"Air": preload("res://art/familiars/air_sylph.png"),
	"Earth": preload("res://art/familiars/earth_badger.png"),
	"Flora": preload("res://art/familiars/flora_mandrake.png"),
	"Shadow": preload("res://art/familiars/shadow_raven.png"),
	"Blood": preload("res://art/familiars/blood_corpse_candle.png"),
}
const FLOATS := ["Fire", "Water", "Air", "Shadow", "Blood"]
# the light of the three that give light (the drake, the sylph and the corpse candle)
const LIGHTS := {
	"Fire": Color(1.0, 0.51, 0.12),
	"Air": Color(0.75, 0.84, 1.0),
	"Blood": Color(0.86, 0.12, 0.2),
}
const LIGHT_ENERGY := 0.6  # set by eye in a dark world (33b step 3); the owner judges it

# the reach of its light, as the other lights report theirs (Eclipse and the sight of a wizard
# read it)
var light_radius := LIGHT_REACH
var school := ""           # the school of the bonded familiar (Fire, Water...)
# whose familiar this is: a Wizard, or a Decoy (its caster's familiar follows it)
var wizard: Node2D
var floats := false        # a floater (see above), or a walker
var _sprite: AnimatedSprite2D
var _light: PointLight2D
var _motes: CPUParticles2D
var _bond_clock := 0.0
var _moving := false


## Gives a wizard the familiar its ledger says it has, and takes away one it no longer has. Called
## every frame by the arena for each wizard, so a bond or a death takes effect at once.
static func keep(w: Wizard) -> void:
	if not w.is_inside_tree():
		return
	var want: String = w.ledger.familiar if w.ledger != null and not w.dead else ""
	# (the meta is read only when it is there: reading or removing a key that is not set logs an error
	# each frame). It is checked before the cast: casting a freed body is an error, and _let_go keeps
	# a freed body off the wizard in the first place.
	var have: Familiar = null
	if w.has_meta(&"familiar"):
		var kept: Variant = w.get_meta(&"familiar")
		if is_instance_valid(kept):
			have = kept as Familiar
	if w.has_meta(&"familiar") and (have == null or have.school != want):
		if have != null and is_instance_valid(have):
			have.queue_free()
		w.remove_meta(&"familiar")
		have = null
	if have == null and want != "":
		var made := Familiar.new()
		made.school = want
		made.wizard = w
		made.floats = FLOATS.has(want) or (w.get_parent() as Arena).flies()
		made.name = "Familiar" + String(w.name)  # the same on every machine, if it is ever shared
		made.global_position = w.global_position
		w.get_parent().add_child(made)
		w.set_meta(&"familiar", made)


## A Decoy copies its caster's familiar: the copy follows the decoy and goes when the decoy does.
## Called deferred from the decoy, as a node may not add a child to its parent while the parent is
## setting up.
static func for_decoy(decoy: Node2D, school_of: String) -> void:
	if not decoy.is_inside_tree():
		return
	var made := Familiar.new()
	made.school = school_of
	made.wizard = decoy
	var arena := decoy.get_parent() as Arena
	made.floats = FLOATS.has(school_of) or (arena != null and arena.flies())
	made.name = "Familiar" + String(decoy.name)
	made.global_position = decoy.global_position
	decoy.get_parent().add_child(made)


## Every familiar in a world is kept up to date (see keep).
static func keep_all(arena: Arena) -> void:
	for w: Wizard in arena.get_tree().get_nodes_in_group("wizards"):
		if is_instance_valid(w) and w.get_parent() == arena:
			keep(w)


func _ready() -> void:
	# a familiar cannot be hit or pushed, and nothing that burns, hurts or touches a wizard counts it
	collision_layer = 0
	collision_mask = 1 if not floats else 0  # the ground (layer 1) only: a walker stands on it
	tree_exiting.connect(_let_go)  # however it goes (leader dead, arena torn down), the wizard lets go
	# a body to stand on the ground with: without one a walker falls through every floor (a
	# CharacterBody2D with no shape is never on the floor). Its layer is 0, so nothing hits it;
	# only the ground is in its mask.
	var body := CollisionShape2D.new()
	body.shape = WalkerShape.of(Vector2(12.0, 24.0))
	body.position = Vector2(0.0, -12.0)  # the feet on the spot it stands
	add_child(body)
	add_to_group("familiars")
	var frames := SpriteFrames.new()
	var texture: Texture2D = PICTURE[school]
	for row in 2:
		var anim := "walk" if row == 0 else "stand"
		frames.add_animation(anim)
		frames.set_animation_loop(anim, true)
		frames.set_animation_speed(anim, WALK_FPS if row == 0 else STAND_FPS)
		for k in FRAMES:
			var cell := AtlasTexture.new()
			cell.atlas = texture
			cell.region = Rect2(k * FRAME.x, row * FRAME.y, FRAME.x, FRAME.y)
			frames.add_frame(anim, cell)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.animation = &"stand"
	_sprite.position = Vector2(0, -FRAME.y * 0.5 + 2.0)  # the feet 2 px above the bottom of the strip
	_sprite.play()
	add_child(_sprite)
	# the sparks drawn round it stay on the screen until it draws again, so hiding redraws once
	_sprite.visibility_changed.connect(queue_redraw)
	if LIGHTS.has(school) and get_tree().get_first_node_in_group("darkness") != null:
		_light = PointLight2D.new()
		_light.texture = Fx.glow("light_01")
		_light.texture_scale = LIGHT_REACH / Fx.TEX_SIZE
		_light.color = LIGHTS[school]
		_light.energy = LIGHT_ENERGY
		_light.position = Vector2(0, -FRAME.y * 0.5)
		add_child(_light)
		add_to_group("lights")  # Eclipse veils it, as it does a Glowcap (the world's laws)
	# Subtle school-colored ambient motes so every familiar feels like a living spirit.
	var col: Color = SpellData.SCHOOL_COLORS[school]
	_motes = Fx.trail(col.lightened(0.18), 6, 1.35, 14.0, Vector2(0, -14), "star_04", 6.5)
	_motes.local_coords = false
	_motes.position = Vector2(0, -FRAME.y * 0.45)
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 12.0
	_motes.material = Fx.additive()
	add_child(_motes)
	_motes.emitting = true
	ArcaneFx.burst_sparks(get_parent(), global_position + Vector2(0, -FRAME.y * 0.45), col,
		8, 48.0, 0.5, 4.2, -16.0, 7)


func _physics_process(delta: float) -> void:
	if _leader_gone():
		queue_free()  # its body goes with its wizard; the bell is laid by the fall (see FamiliarBell)
		return
	var goal := _goal()
	var far := global_position.distance_to(goal) > TELEPORT_FAR
	if floats:
		if far:
			_teleport_to(goal)
		else:
			global_position = global_position.lerp(goal, 1.0 - exp(-EASE * delta))
		velocity = Vector2.ZERO
		_sprite.flip_h = _facing() < 0.0
	else:
		if far:
			var spot: Variant = _solid_spot_behind()
			if spot != null:
				_teleport_to(spot)
		_walk(goal, delta)
	_show_as_wizard_does()
	_set_picture()
	_bond_clock += delta
	if _sprite.visible:
		queue_redraw()


func _draw() -> void:
	if _sprite == null or not _sprite.visible:
		return
	var col: Color = SpellData.SCHOOL_COLORS[school]
	var center := Vector2(0, -FRAME.y * 0.5 + 2.0)
	var a := (0.6 if floats else 0.42) * _sprite.modulate.a
	ArcaneFx.draw_orbit_sparks(self, center, 22.0, 14.0, _bond_clock * 1.9, 2, col, 3.2, a)


## The place it waits: beside its wizard, on the side away from where the wizard faces (a floater
## is above it).
func _goal() -> Vector2:
	var at := wizard.global_position + Vector2(-_facing() * BEHIND, 0.0)
	if floats:
		at.y -= FLOAT_HEIGHT
	return at


## True once the wizard has died (or its decoy has gone).
## Takes this familiar off its wizard's meta when it leaves the tree, so the wizard never holds a
## freed body. Only if the meta is this familiar: a newer familiar on the same wizard is left alone.
func _let_go() -> void:
	if wizard != null and is_instance_valid(wizard) and wizard.has_meta(&"familiar") \
			and wizard.get_meta(&"familiar") == self:
		wizard.remove_meta(&"familiar")


func _leader_gone() -> bool:
	if wizard == null or not is_instance_valid(wizard) or wizard.is_queued_for_deletion():
		return true
	return wizard is Wizard and (wizard as Wizard).dead


## The way the wizard faces (a decoy's familiar faces right).
func _facing() -> float:
	if wizard is Wizard:
		return -1.0 if (wizard as Wizard).facing < 0.0 else 1.0
	return 1.0


## A walker runs toward its goal at the wizard's pace (never jumping), stops at a drop or at liquid
## it may not enter, and steps up one tile at most.
func _walk(goal: Vector2, delta: float) -> void:
	var dx := goal.x - global_position.x
	if absf(dx) < 2.0:
		velocity.x = 0.0
	else:
		velocity.x = signf(dx) * minf(Wizard.SPEED, absf(dx) * 8.0)
	if not is_on_floor():
		velocity.y += ProjectSettings.get_setting("physics/2d/default_gravity") * delta
	else:
		velocity.y = 0.0
	var ahead := global_position + Vector2(signf(velocity.x) * 20.0, 0.0)
	if velocity.x != 0.0 and (not _ground_at(ahead) or _liquid_blocks(ahead)):
		velocity.x = 0.0
	var motion := Vector2(velocity.x * delta, 0.0)
	if motion.x != 0.0 and is_on_floor() and test_move(global_transform, motion) \
			and not test_move(global_transform.translated(Vector2(0.0, -STEP_UP)), motion):
		global_position.y -= STEP_UP  # a rise of one tile is a step, not a jump
	move_and_slide()


## True when there is ground a step ahead (a walker does not walk off a drop).
func _ground_at(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(point + Vector2(0.0, -24.0),
		point + Vector2(0.0, 40.0))
	query.collision_mask = 1
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## True when a walker may not step into this place: lava is never walked on, and water is not
## either.
func _liquid_blocks(point: Vector2) -> bool:
	for pond: Node in get_tree().get_nodes_in_group("ponds"):
		if pond.has_method("wet_at") and pond.wet_at(point) and pond.lava:
			return true  # lava: no familiar walks in it
	return school != "Water" and SpellLimits.in_water(get_tree(), point)


## A solid place behind the wizard for a walker to be put down on: the ground there, not liquid.
## Null
## when there is none (the wizard is in the air, over liquid or on a vine), and the walker waits.
func _solid_spot_behind() -> Variant:
	if not wizard is Wizard or not WizardNet.stands(wizard as Wizard) \
			or (wizard as Wizard).vine.hanging():
		return null  # (a decoy's familiar is not put down anywhere: it just follows, see _walk)
	for d in [40.0, 48.0, 56.0, 64.0, 32.0, 24.0, 16.0, 8.0, 0.0]:
		var at := wizard.global_position + Vector2(-_facing() * d, -8.0)
		var query := PhysicsRayQueryParameters2D.create(at, at + Vector2(0.0, 48.0))
		query.collision_mask = 1
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var spot: Vector2 = hit["position"] + Vector2(0.0, -1.0)
		if not _liquid_blocks(spot):
			return spot
	return null


## Shadow Step's swirl at both ends, in the familiar's color, then it is there. Whoever cannot see
## its wizard on this screen gets no swirl and no sound: they would show where the wizard stands.
func _teleport_to(spot: Vector2) -> void:
	var from := global_position
	global_position = spot
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	if wizard is Wizard and _wizard_hidden():
		return
	var color: Color = SpellData.SCHOOL_COLORS[school]
	Fx.step_swirl(get_parent(), from, spot, color, 40.0, 16.0, 10, 90.0)
	Sfx.cue("Shadow Step", "dark_whoosh", spot, -2.0)  # the same whoosh as Shadow Step


## True when this screen does not show its wizard: faded from it, or out of its view. A wizard this
## screen is not told of is not drawn, so its familiar must not be either: it would stand alone
## where the wizard was last seen (issue #35).
func _wizard_hidden() -> bool:
	return WizardStatus.is_unseen(wizard as Wizard) or (wizard as Wizard).out_of_sight


## It is seen exactly when its wizard is: a faded wizard's familiar fades too, and its light goes
## out.
func _show_as_wizard_does() -> void:
	# a faded wizard's familiar is hidden from every screen but its own person's, where it is faint
	if not wizard is Wizard:
		return  # a decoy's familiar is seen as the decoy is
	var faded := WizardStatus.is_faded(wizard as Wizard)
	var shown := WizardStatus.is_shown(wizard as Wizard)
	_sprite.visible = not _wizard_hidden()
	_sprite.modulate.a = Wizard.FADE_ALPHA if faded else 1.0
	if _light != null:
		var lit := shown
		_light.enabled = lit
		# (the group "lights" is what an Eclipse cuts holes round: one that is out is not in it)
		if lit and not is_in_group("lights"):
			add_to_group("lights")
		elif not lit and is_in_group("lights"):
			remove_from_group("lights")
	if _motes != null:
		_motes.emitting = shown


## The picture: the walk while it moves, the stand while it waits, turned the way it goes.
func _set_picture() -> void:
	var dist := global_position.distance_to(_goal())
	if floats:
		if _moving:
			_moving = dist > 5.0
		else:
			_moving = dist > 11.0
		var bob := roundf(sin(_bond_clock * 2.6) * FLOAT_BOB)
		_sprite.position.y = -FRAME.y * 0.5 + 2.0 + bob
		_sprite.flip_h = _facing() < 0.0
	else:
		if _moving:
			_moving = absf(velocity.x) > 8.0
		else:
			_moving = absf(velocity.x) > 16.0
		_sprite.position.y = -FRAME.y * 0.5 + 2.0
		if absf(velocity.x) > 1.0:
			_sprite.flip_h = velocity.x < 0.0
	var anim := &"walk" if _moving else &"stand"
	if _sprite.animation != anim:
		_sprite.play(anim)
