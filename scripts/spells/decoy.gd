class_name Decoy
extends Node2D

## Decoy: a shadow of the wizard, standing where the eight was drawn (its caster sees a violet
## ghost, to tell it from themself; anyone else sees a plain wizard). Enemies that can see it go for
## it instead of the
## wizard. It takes the hits meant for you until it is worn through or its time runs out. The left
## and right arrow keys walk it
## about, so it can be made to look alive, or lead whatever watches it away.

const SECONDS := 24.0
const WALK := 170.0
const FALL := 600.0
const STEP := 18.0  # the highest step it walks up
const HEALTH := 40
const HALF_WIDTH := 12.0  # half as wide as a wizard's body (see scenes/wizard_hitbox.tscn)
# the wizard's own body: a shadow is made out by any part of it, as they are (see Sight), or
# standing half out of a cloud would give it away. Under a plain node it is nothing to run into.
const HITBOX := preload("res://scenes/wizard_hitbox.tscn")
# how many of its decoys a person is told, in a run of the game, that the arrow keys walk them
# (owner, 2026-11-21: make it clear)
const HINT_TIMES := 4
const HINT_SECONDS := 8.0  # how long the words stay if the decoy is not moved


var level := 1  # the spell's level when cast (SpellCast.add sets it)
var seconds := SECONDS  # grown with the level in _ready
var hp := HEALTH
# true on the machine of the person who cast it: only they see it as a ghost, and are told how to
# walk it; the rest see a wizard
var mine := false
# the figure of the wizard who cast it, and the colors worn: a decoy is a shadow of the caster as
# they look
var look := PartsLook.DEFAULT_LOOK
var caster: Wizard  # whose shadow it is (a brain fooled by it takes it for them)
var familiar := ""  # the school of the caster's familiar as it was cast ("" for none)
var state: MatchState  # what counts the words it has said to the person (see decoy_hints)
var _age := 0.0
var _dead := false
var _body: AnimatedSprite2D
var _magic: MagicLayer  # a decoy of a wizard made of parts shows the glow of their staff too
var _flash := 0.0
var _facing := 1.0
var _hint: Label
var _hint_done := false
# where the machine that decides for it last said it is, and which way it walks (see ThingNet)
var _told_at := Vector2.INF
var _told_walk := 0.0
var _tell_in := 0.0


## The decoy that is nearest to a point and close enough to be noticed, or null.
static func nearest(tree: SceneTree, point: Vector2, within: float) -> Decoy:
	var standing := tree.get_nodes_in_group("decoys").filter(func(decoy: Decoy) -> bool:
		return not decoy.is_dead())
	return SpellTargets.nearest_to(standing, point, within) as Decoy


## (A method of the decoy's own, so that one gone before the next frame is simply never asked.)
func _bring_familiar(school: String) -> void:
	Familiar.for_decoy(self, school)


func _ready() -> void:
	seconds = Spell.grown_for("Decoy", "seconds", SECONDS, level)
	add_to_group("decoys")
	add_to_group("lasting")
	add_child(HITBOX.instantiate())
	_body = PartsSprite.new()
	var magic := WizardLook.dress_sprite(_body, look)
	_body.tint(Color(0.5, 0.35, 0.75, 0.0))
	_body.play("idle")
	add_child(_body)
	# a caster with a familiar has a copy of it that follows the decoy (33_familiars.md)
	if familiar != "":
		_bring_familiar.call_deferred(familiar)
	if magic != null:
		_magic = magic
		# a decoy is a shadow: its staff shows the school it was made with
		magic.paint(SpellData.SCHOOL_COLORS["Shadow"])
		add_child(magic)
	Fx.burst(get_parent(), center(), Color("#9a70d0"), 14, 110.0, 0.5, true)
	Sfx.cue("Decoy", "dark_whoosh", global_position, -4.0)


func center() -> Vector2:
	return global_position + Vector2(0, -Wizard.BODY_HEIGHT * 0.5)


## True when a shot this wide, flying from one point to another, runs into it: it stands as wide and
## as tall as a wizard.
func met_by(from: Vector2, to: Vector2, shot_radius: float) -> bool:
	var points := Geometry2D.get_closest_points_between_segments(from, to,
		global_position + Vector2(0, -HALF_WIDTH),
		global_position + Vector2(0, HALF_WIDTH - Wizard.BODY_HEIGHT))
	return points[0].distance_to(points[1]) < HALF_WIDTH + shot_radius


## Seconds since it was conjured: one seen coming out of nothing is known for a shadow.
func age() -> float:
	return _age


func is_dead() -> bool:
	return _dead


## An enemy hits the decoy. The machine that drives its caster says what that does to it, and tells
## the others (a hazard is on every machine, and strikes it on each).
func take_damage(amount: int, _school := "", _by: Node = null) -> void:
	if _dead or not ThingNet.decides(self):
		return
	ThingNet.tell(self, [hp - amount, amount])
	heard([hp - amount, amount])


## A blow told of by another machine.
func struck(damage: float, _at: Vector2) -> void:
	take_damage(roundi(damage))


## A blow has left it this much health. It shows no blood: it flickers, and fades when it has had
## enough.
func heard(what: Array) -> void:
	hp = what[0]
	var amount: int = what[1]
	_flash = 0.25
	FloatText.spawn(get_parent(), center() + Vector2(0, -50), "%d" % amount, Color("#c8a8ff"), 0.9)
	if hp <= 0:
		_vanish()


func _physics_process(delta: float) -> void:
	_age += delta
	_flash = maxf(_flash - delta, 0.0)
	_walk(delta)
	_tend_hint()
	var alpha := clampf(_age / 0.3, 0.0, 1.0) * clampf((seconds - _age) / 0.8, 0.0, 1.0)
	if not mine:
		_body.tint(Color.WHITE)  # to everyone else it is a wizard like any other
	else:
		_body.tint(Color(1.0, 1.0, 1.0, 0.9) if _flash > 0.0 else Color(0.5, 0.35, 0.75, 0.75 * alpha))
	if _magic != null:
		_magic.mirror(_body)
	if _age >= seconds:
		_vanish()


## Tells whoever cast it, in words over it, to move it with the arrow keys: until they have, or the
## words have been there a while, and for their first few decoys only.
func _tend_hint() -> void:
	if not mine or _hint_done:
		return
	if _hint == null:
		if state.decoy_hints >= HINT_TIMES:
			_hint_done = true
			return
		state.decoy_hints += 1
		_hint = Label.new()
		_hint.text = "Move it with the arrow keys"
		_hint.add_theme_font_override("font", FloatText.font())
		_hint.add_theme_font_size_override("font_size", 18)
		_hint.add_theme_color_override("font_color", Color("#e0ccff"))
		_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.12))
		_hint.add_theme_constant_override("outline_size", 5)
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint.z_index = 50
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.size = Vector2(260, 26)
		_hint.position = Vector2(-130.0, -Wizard.BODY_HEIGHT - 44.0)
		add_child(_hint)
	if _walked() != 0.0 or _age > HINT_SECONDS:
		_hint_done = true
		var tween := _hint.create_tween()
		tween.tween_property(_hint, "modulate:a", 0.0, 0.4)
		tween.tween_callback(_hint.queue_free)


## Which way its caster's keys walk it, -1 to 1: they are on the record of the caster's tick like
## every key (see `PersonInput`).
func _walked() -> float:
	return caster.pad.record.decoy if is_instance_valid(caster) else 0.0


## The machine that decides for it says where it is.
func placed(what: Array) -> void:
	_told_at = what[0]
	_told_walk = what[1]
	if _told_walk != 0.0:
		_facing = _told_walk


func _walk(delta: float) -> void:
	var walking := false
	if ThingNet.decides(self):
		walking = _walk_by_keys(delta)
		_tell_in -= delta
		if _tell_in <= 0.0:
			_tell_in = ThingNet.PLACED_EVERY
			ThingNet.tell_place(self, [global_position, _facing if walking else 0.0])
	elif _told_at != Vector2.INF:
		walking = _told_walk != 0.0
		global_position = global_position.lerp(_told_at, Wizard.GLIDE)
	_body.flip_h = _facing < 0.0
	var animation := "run" if walking else "idle"
	if _body.animation != animation:
		_body.play(animation)


## The arrow keys walk it, over the ground, platforms and boughs and up and down their slopes, and
## stopped by a wall; it drops off the end of them. True while it walks.
func _walk_by_keys(delta: float) -> bool:
	var dir := _walked()
	var space := get_world_2d().direct_space_state
	var walking := false
	if dir != 0.0:
		_facing = dir
		var ahead := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -STEP - 4.0),
			global_position + Vector2(dir * 22.0, -STEP - 4.0))
		ahead.collision_mask = 1
		if space.intersect_ray(ahead).is_empty():
			global_position.x += dir * WALK * delta
			walking = true
	# It stands on what a wizard stands on: solid ground, stepped up onto from as high as STEP, and
	# a platform or a bough only from on it, as they are passed through from below.
	var solid := SpellTargets.solid_below(get_world_2d(), global_position + Vector2(0, -STEP - 4.0),
		900.0).y
	var ground := minf(solid, SpellTargets.ground_below(get_world_2d(), global_position, 900.0).y)
	if ground < global_position.y:
		global_position.y = maxf(ground, global_position.y - 300.0 * delta)  # up a slope
	else:
		global_position.y = minf(ground, global_position.y + FALL * delta)
	return walking


func _vanish() -> void:
	if _dead:
		return
	_dead = true
	remove_from_group("decoys")
	Fx.burst(get_parent(), center(), Color("#9a70d0"), 14, 110.0, 0.5, true)
	queue_free()


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "hp", "_facing", "look", "familiar"])
