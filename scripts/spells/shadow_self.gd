class_name ShadowSelf
extends Wizard

## Shadow Cast: a black shadow of the caster that stands where it was drawn and casts whatever they
## cast, half a second behind them. It is a `Wizard` so that every spell can be cast by it as by
## anyone, with no spell knowing about it. It is left out of the group "wizards": nobody can aim at
## it, strike it, watch it or play it.
##
## It is made once for each wizard and never freed while the world stands (a spell it cast may
## outlive it, and one that asks after its caster finds them gone, `dead`). Casting again moves it.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")
const BEHIND := 30           # physics ticks between the caster's spell and the copy (half a second)
const SHADE := Color(0.05, 0.02, 0.1, 0.94)

var master: Wizard
var left := 0.0
var taken := 0.0
var _spot := Vector2.ZERO
var _waiting: Array[Dictionary] = []  # the casts to copy, each with the ticks left before it
var _posing := 0.0


## The shadow of a wizard, standing or not; null when they have never made one here.
static func of(arena: Node, wizard: Wizard) -> ShadowSelf:
	return arena.get_node_or_null("Shadow_%s" % wizard.name) as ShadowSelf


## Stands a wizard's shadow where the stroke was drawn: in the air there, or on the ground if that
## is within half a body below.
static func stand(arena: Arena, caster: Wizard, point: Vector2, level: int) -> ShadowSelf:
	var half := Vector2(0.0, Wizard.BODY_HEIGHT * 0.5)
	var at := point + half
	var query := PhysicsRayQueryParameters2D.create(point, at + Vector2(0.0, 4.0))
	query.collision_mask = 1 | 16
	var hit := arena.get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = hit["position"]
	var shade := of(arena, caster)
	if shade == null:
		shade = _make(arena, caster, at)
	var spell: Spell = SpellData.spells["Shadow Cast"]
	shade._appear(at, spell.grown("seconds", spell.lasts, level))
	return shade


static func _make(arena: Arena, caster: Wizard, at: Vector2) -> ShadowSelf:
	var body := WIZARD_SCENE.instantiate()
	body.set_script(ShadowSelf)
	var shade := body as ShadowSelf
	shade.name = "Shadow_%s" % caster.name
	shade.master = caster
	shade.look = caster.look
	shade.human = false
	shade.peer = caster.peer
	shade.flying = caster.flying
	shade.fly_box = caster.fly_box
	shade.ledger = caster.ledger  # its spells are cast at the levels its caster holds them
	shade.position = at
	shade.set_multiplayer_authority(caster.get_multiplayer_authority())
	arena.add_child(shade)
	caster.damaged.connect(shade.caster_hurt)
	return shade


func _ready() -> void:
	super()
	remove_from_group("wizards")
	# (with no brain it reads as a person's wizard: it is nobody's, and has no camera)
	remove_from_group("player")
	var camera := get_node_or_null("Camera2D")
	if camera != null:
		camera.queue_free()
	collision_layer = 0
	collision_mask = 0
	sprite.tint(SHADE)
	magic.paint(SHADE)  # (its staff's flash is dark too)


func _appear(at: Vector2, seconds: float) -> void:
	_spot = at
	global_position = at
	reset_physics_interpolation()
	dead = false
	visible = true
	left = seconds
	taken = 0.0
	facing = WizardStance.turned(master)
	sprite.play("idle")
	Fx.burst(get_parent(), center(), SpellData.SCHOOL_COLORS["Shadow"], 14, 110.0, 0.5, true)
	Sfx.cue("Shadow Cast", "appear", center(), -4.0)


## A spell its caster has just cast, to be copied half a second from now.
func hear(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary) -> void:
	if dead:
		return
	_waiting.append({"ticks": BEHIND, "facing": WizardStance.turned(master), "spell": spell,
		"targeting": targeting, "origin": origin,
		"aim": aim, "info": info.duplicate(true)})


## Turns the figure to a spell going off, as a wizard moves for it.
func show_spell(spell: String, toward: float) -> void:
	if toward != 0.0:
		facing = signf(toward)
	if not WizardShow.uses_parts(self):
		return  # (a shadow in a bear's or a golem's shape only stands)
	var anim := CastStyles.anim_for(spell)
	if anim == "release":
		anim = pose.weapon_anim("release")
	if not PartFrames.has(anim):
		return
	sprite.play(anim)
	sprite.set_frame_and_progress(0, 0.0)
	_posing = float(CastStyles.HELD.get(anim, minf(WizardPose.length_of(anim), 0.5)))


## It ends: the figure goes, and what it had still to copy is not cast.
func vanish() -> void:
	if dead:
		return
	dead = true
	visible = false
	_waiting.clear()
	bear.end()
	golem.end()
	Fx.burst(get_parent(), center(), SpellData.SCHOOL_COLORS["Shadow"], 14, 110.0, 0.5, true)


## (a cast made ahead of the server, and refused by it, is taken back by this name)
func end() -> void:
	vanish()


## Harm its caster has taken since it appeared: by a blow, or a breath run out.
func caster_hurt(amount: float) -> void:
	if dead or master.is_likeness():
		return
	taken += amount
	if taken >= float(SpellData.spells["Shadow Cast"].helps["breaks_at"]):
		vanish()
		Net.send(self, &"_gone")


## (the machine that drives the caster counts their harm, and tells the rest)
@rpc("authority", "call_remote", "reliable")
func _gone() -> void:
	vanish()


func _physics_process(delta: float) -> void:
	if dead:
		return
	left -= delta
	if left <= 0.0 or not is_instance_valid(master) or master.dead:
		vanish()
		return
	# whatever its own copies would do to the body that cast them, it has none to move
	global_position = _spot
	velocity = Vector2.ZERO
	shove = Vector2.ZERO
	WizardBody.tick_timers(self, delta)
	sprite.tint(SHADE)  # (a change of shape puts other pictures on)
	for cast: Dictionary in _waiting.duplicate():
		cast["ticks"] -= 1
		if cast["ticks"] <= 0:
			_waiting.erase(cast)
			facing = cast["facing"]
			(get_parent() as Arena).casting.copy(self, cast["spell"], cast["targeting"], cast["origin"],
				cast["aim"], cast["info"])
		if dead:
			return


# It stands and casts: none of the poses, flinches or tints a wizard's body is given.
func _process(delta: float) -> void:
	_posing = maxf(_posing - delta, 0.0)
	if _posing <= 0.0 and WizardShow.uses_parts(self) and sprite.animation != &"idle":
		sprite.play("idle")
	sprite.flip_h = facing < 0.0
	if magic.visible:
		magic.mirror(sprite)


# Nothing touches it: it is a shadow.
func take_damage(_amount: int, _grace_hit := true, _projectile := false, _source: Object = null,
	_by: Node = null) -> void:
	pass


func heal(_amount: float, _predicted := false) -> void:
	pass


func soak(_surface_y: float, _lava: bool) -> void:
	pass


func apply_debuff(_kind: String, _seconds: float) -> void:
	pass


func freeze(_seconds: float) -> bool:
	return false


func faint(_seconds := FAINT_TIME) -> void:
	pass


func pull(_force: Vector2, _delta: float) -> void:
	pass


func push(_impulse: Vector2) -> void:
	pass


func _draw() -> void:
	pass  # (no shadow on the ground under a shadow)


func _on_animation_finished() -> void:
	pass  # (a wizard's fallen body fades away: this one never falls)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["left", "taken", "_spot", "facing"])
