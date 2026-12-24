class_name WizardShow
extends RefCounted

## How a wizard looks and moves its picture: the frames it wears, the colors, the animation picked
## each frame, the gem and staff tip, and what is drawn over it. Each function takes the wizard it
## is about (`w`) first. These were Wizard's own methods; the drawing is unchanged.


## True for a wizard that is not a bear or a golem: it is made of parts, with all of the animations
## and a magic layer.
static func uses_parts(w: Wizard) -> bool:
	return not w.bear.on and not w.golem.shown


## True while the wizard has taken another body, the werebear's or the golem's: no spells, and a
## fight with the body alone.
static func shifted(w: Wizard) -> bool:
	return w.bear.on or w.golem.on


## The layer over a wizard made of parts that holds its gem and spell effects, which a shader colors
## (see MagicLayer).
static func make_magic(w: Wizard) -> void:
	w.magic = MagicLayer.new()
	w.add_child(w.magic)
	w.move_child(w.magic, w.sprite.get_index() + 1)


## Puts on the frames of the wizard's look. A network game gives each seat its own look, after the
## scene's wizard is ready.
static func dress(w: Wizard) -> void:
	var folder := ""
	w.sprite.scale = Vector2.ONE
	w.magic.detach()
	if w.bear.on:
		folder = "bear"
	elif w.golem.shown:
		folder = "golem"  # the stone of the world, over the picture of a golem (see the shader's stone)
	else:
		var config := PartsLook.decode(w.look)
		# (a look that is not one of parts is never worn: this is for safety)
		var made := w.look if not config.is_empty() else PartsLook.DEFAULT_LOOK
		if config.is_empty():
			config = PartsLook.default_config()
		w.art = ""
		w.sprite.wear(made)
		w.gem = _gem_of(made)
		w.sprite.play("idle")
		w.magic.attach(w.sprite, config["weapon"])
		paint(w)
		_sink_anew(w)
		return
	w.art = folder
	w.sprite.wear_frames(CharFrames.build(GolemForm.FRAMES if w.golem.shown
		else "res://art/chars/" + folder,
		GolemForm.ANIMATIONS if w.golem.shown else Wizard.ANIMATIONS))
	# the frames' bottom edge is the feet
	w.sprite.offset = Vector2(0, -PixelArt.CHARACTERS[folder]["size"].y * 0.5)
	w.sprite.play("idle")
	paint(w)
	_sink_anew(w)


## A wizard that changes shape while stuck in the ground is cut off at its new body's waist: the cut
## of the old one hid a bear entirely.
static func _sink_anew(w: Wizard) -> void:
	if w.sunk:
		sink(w, true)


## How far a body stuck in the ground is drawn below where it stands. A bear or a golem is lower than
## a wizard: sunk as far as one, nothing of it was left over the ground.
static func sunk_by(w: Wizard) -> float:
	return 57.0 if uses_parts(w) else 0.3 * float(PixelArt.CHARACTERS[w.art]["size"].y)


## The school a wizard's gem shows before it has drawn a spell: its own, chosen by its look (every
## wizard is a different color, and the player does not choose).
static func _gem_of(of_look: String) -> Color:
	var schools := SpellData.SCHOOL_COLORS.keys()
	return SpellData.SCHOOL_COLORS[schools[absi(of_look.hash()) % schools.size()]]


## What the magic layer is colored for the animation: the school of the last spell drawn, but a
## dazed wizard's stars are yellow and a thaw's shards are ice.
static func _magic_color(w: Wizard, anim: StringName) -> Color:
	match anim:
		&"dazed":
			return Color("#ffe066")
		&"frozen", &"thaw":
			return Color("#bfe6ff")
	return w.gem


## Draws the wizard on this machine unless something hides it here: it is faded from sight, out of
## play, inside a Flytrap, or the server has stopped telling of it. Called when one of the four
## changes.
static func show_or_hide(w: Wizard) -> void:
	w.visible = not (w.faded_out or w.gone or w.swallowed or w.out_of_sight)


## Draws the wizard sunk in the ground to the waist (cut off there, see the shader's cut), or
## standing on it again, whole.
static func sink(w: Wizard, down: bool) -> void:
	w.sunk = down
	var height := 138.0 if uses_parts(w) else float(PixelArt.CHARACTERS[w.art]["size"].y)
	# where the waist is, from the sprite's own middle
	var cut := w.sprite.offset.y + (0.7 - 0.5) * height if down else 1.0e9
	w.body_material.set_shader_parameter("cut", cut)
	w.magic.set_cut(cut)
	w.sprite.position = Vector2(0, sunk_by(w)) if down else Vector2.ZERO


## Puts its set of colors on the sprite (the material is made a little after the frames are put on).
static func paint(w: Wizard) -> void:
	if w.body_material != null:
		# a bear keeps its own colors
		WizardLook.paint(w.body_material, w.look, 0 if w.bear.on or w.golem.shown else w.palette)
		w.body_material.set_shader_parameter("stone", 1.0 if w.golem.shown else 0.0)
		if w.golem.shown:
			var arena := w.get_parent()
			var rock: Texture2D = (arena.earth_texture() if arena != null
				and arena.has_method("earth_texture") else null)
			# the very ground the wizard stands on
			w.body_material.set_shader_parameter("ground", rock if rock != null else Wizard.GOLEM_EARTH)


## The wizard has won the match.
static func celebrate(w: Wizard) -> void:
	if uses_parts(w) and not w.dead:
		w.pose.play_once("victory")


## A spell goes off (see CastStyles): a wizard made of parts moves its body as that spell asks.
static func show_cast(w: Wizard, spell: String, toward := 0.0) -> void:
	if uses_parts(w):
		w.pose.cast(spell, toward)


## The body thrusts for this long: a spell goes off, or a claw swipes.
static func thrust(w: Wizard, seconds: float) -> void:
	w.releasing = seconds


## A punch is thrown: a wizard made of parts puts its weapon away and jabs, an older figure thrusts
## as it casts.
static func show_punch(w: Wizard) -> void:
	if uses_parts(w):
		w.pose.punch()
	else:
		thrust(w, 0.2)


## Called when a spell goes off: the wizard thrusts its staff forward once.
static func play_cast_release(w: Wizard) -> void:
	w.releasing = 0.3
	w.sprite.play(w.pose.weapon_anim("release") if uses_parts(w) else "release")


## A bear's swipe, from its first frame even when the last one has only just ended.
static func rear_up(w: Wizard, seconds: float) -> void:
	thrust(w, seconds)
	w.sprite.play("release")
	w.sprite.set_frame_and_progress(0, 0.0)


## The middle of the wizard's body, relative to its feet.
static func center_offset() -> Vector2:
	return Vector2(0, -Wizard.BODY_HEIGHT * 0.5)


## Where the wizard's mouth is, for Fire Breath.
static func mouth(w: Wizard) -> Vector2:
	# at the front of the wizard, around the face
	return w.global_position + Vector2(26.0 * w.facing, -56.0)


## Where the end of the staff, wand or blade is right now, in the world: the place a stream of water
## or a beam leaves from. The rig that drew the weapon says where
## it is in every frame (`PartFrames.tip_of`). A wizard without parts, a bear or a golem has none
## and gives the mouth.
static func tip(w: Wizard) -> Vector2:
	if w.magic == null or not w.magic.visible or w.golem.shown or w.bear.on:
		return mouth(w)
	return _tip_at(w, String(w.magic.animation), w.magic.frame, w.magic.flip_h)


## Where the gem will be a moment from now, when the staff is thrust out as the spell goes off. A
## spell is made the instant the stroke ends, before the
## body has changed to that pose, so what leaves the staff leaves from here and not from wherever
## the staff was held while drawing.
static func launch_tip(w: Wizard) -> Vector2:
	if w.magic == null or not w.magic.visible or w.golem.shown or w.bear.on:
		return mouth(w)
	var thrown := PartFrames.weapon_anim(w.magic.weapon, "release")
	return _tip_at(w, thrown, 1, w.facing < 0.0)


## The weapon's tip in one frame, in the world, as the body is placed now (turned the way `flipped`
## says).
static func _tip_at(w: Wizard, anim: String, frame: int, flipped: bool) -> Vector2:
	var spot: Variant = PartFrames.tip_of(w.magic.weapon, anim, frame)
	if spot == null:
		return mouth(w)
	var local: Vector2 = spot
	if flipped:
		local.x = -local.x
	return w.magic.to_global(local + w.magic.offset)


## Picks the animation for what the wizard is doing, faces the way it is moving, and flashes when
## hit.
static func animate(w: Wizard, delta: float) -> void:
	var parts := uses_parts(w)
	w.releasing = maxf(w.releasing - delta, 0.0)
	w.hurt_anim = maxf(w.hurt_anim - delta, 0.0)
	var wanted := "idle"
	if w.is_likeness():
		wanted = w.shown_anim
	elif parts:
		w.pose.tick(delta)
		wanted = w.pose.pick(delta)
	elif w.dead or w.fainted:
		wanted = "death"
	elif w.golem.shown and w.golem.anim() != "":
		wanted = w.golem.anim()  # standing up, a smash, a landing
	elif w.hurt_anim > 0.0:
		wanted = "hit"
	elif w.releasing > 0.0:
		wanted = "release"
	elif w.casting:
		wanted = "cast"
	elif w.flying:
		# (there is no ground to run on: it rises or it falls, whichever way it steers, owner 2026-11-12)
		wanted = "jump" if w.velocity.y < -40.0 else "fall"
	elif not w.is_on_floor():
		wanted = "jump" if w.velocity.y < 0.0 else "fall"
	elif absf(w.velocity.x - w.wind) > 10.0:  # the wind can push a wizard along without a step
		wanted = "run"
	var set_in_ice := w.is_frozen() and not w.dead  # held on the very frame it was caught on
	if not set_in_ice and not w.sprite.sprite_frames.has_animation(wanted):
		# (another machine's word for a shape it had a moment ago, or has already: this body, whether made
		# of parts, a bear or a golem, has no such animation)
		wanted = "idle"
	if set_in_ice:
		wanted = String(w.sprite.animation)  # held in the pose it was caught in
	elif w.sprite.animation != wanted:
		w.sprite.play(wanted)
	elif parts and w.pose.restart:
		w.sprite.play(wanted)
		w.sprite.set_frame_and_progress(0, 0.0)  # the same animation again from its first frame
	w.pose.restart = false
	w.sprite.speed_scale = 0.0 if set_in_ice else 1.0  # nothing moves inside the ice
	if not w.is_likeness():
		# (a likeness keeps what it was told, whatever it could draw of it: it is told only of a change)
		w.shown_anim = wanted
	w.sprite.flip_h = (w.look_dir if w.look_dir != 0.0 and parts else w.facing) < 0.0
	if parts and wanted == "turn" and w.sprite.frame < 1:
		# a turn begins facing the old way and swings round at its second frame
		w.sprite.flip_h = not w.sprite.flip_h
	w.flash = maxf(w.flash - delta, 0.0)
	# After a hit the wizard blinks while it can't be hurt again. (Not the winner of a match, who
	# can't be hurt at all.)
	var safe_for := maxf(w.grace, w.untouchable if w.untouchable < WizardBody.FOR_GOOD * 0.5 else 0.0)
	var blink := safe_for > 0.0 and int(safe_for * 20.0) % 2 == 0
	w.lungs.dry(delta)
	# a wizard faded from sight is not drawn at all for anyone but themselves (the wizard is left as it
	# was when it comes back)
	if WizardStatus.is_unseen(w) != w.faded_out:
		w.faded_out = WizardStatus.is_unseen(w)
		show_or_hide(w)
	w.sprite.tint(Color(1.0, 0.45, 0.45) if w.flash > 0.0 else Color(1.0, 1.0, 1.0,
		0.55 if blink else (Wizard.FADE_ALPHA if WizardStatus.is_faded(w) else 1.0)))
	var glassy := w.marks & Wizard.OBSIDIAN != 0 if w.is_likeness() else w.obsidian_time > 0.0
	var veiled := w.marks & Wizard.VEILED != 0 if w.is_likeness() else w.veil > 0
	# black glass with a sheen running over it
	w.body_material.set_shader_parameter("obsidian", 1.0 if glassy and w.flash <= 0.0 else 0.0)
	# a wizard under a Crimson Veil is tinted red while it holds
	w.body_material.set_shader_parameter("aura", 1.0 if veiled and w.flash <= 0.0 else 0.0)
	if w.magic.visible:
		if w.cast_color != Color.WHITE and w.casting:
			w.gem = w.cast_color  # the gem takes the school of the spell being drawn, and keeps it
		w.magic.paint(_magic_color(w, w.sprite.animation))
		w.magic.mirror(w.sprite)  # (it fades and blinks with the body, but does not flash red)


## Things drawn over the sprite: the stroke any other wizard is drawing (a brain's, or a
## person's on another machine), which grows as the spell does so that it can be read and broken.
## Your own is the caster's trail.
static func draw_overlay(w: Wizard) -> void:
	if w.dead:
		return
	# the words of a chant, as they are typed: a stroke is seen being drawn, and so are these
	if w.shown_words != "" and not WizardNet.is_person(w):
		var font := ThemeDB.fallback_font
		var size := 13
		var width := font.get_string_size(w.shown_words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var at := Vector2(clampf(-width * 0.5, -150.0, 0.0), -Wizard.BODY_HEIGHT - 26.0)
		w.overlay.draw_string_outline(font, at, w.shown_words, HORIZONTAL_ALIGNMENT_LEFT, 300.0, size, 4,
			Color(0.05, 0.03, 0.02, 0.9))
		w.overlay.draw_string(font, at, w.shown_words, HORIZONTAL_ALIGNMENT_LEFT, 300.0, size,
			Color(0.93, 0.85, 0.62))
	if w.shown_stroke.size() >= 2 and not WizardNet.is_person(w):
		var local := PackedVector2Array()
		for point in w.shown_stroke:
			local.append(point - w.global_position)
		var c := w.cast_color
		w.overlay.draw_polyline(local, Color(c.r, c.g, c.b, 0.25), 7.0)
		w.overlay.draw_polyline(local, Color(c.r, c.g, c.b, 0.9), 3.0)
		w.overlay.draw_polyline(local, Color(1.0, 1.0, 1.0, 0.9), 1.0)
		Fx.draw_glow(w.overlay, local[local.size() - 1], 8.0, Color(c.r, c.g, c.b, 0.9))


## A soft shadow on the ground under the wizard. It shrinks and fades the higher the wizard is above
## the ground.
static func shadow(w: Wizard) -> void:
	var below := _ground_distance(w)
	if below < 0.0:
		return
	var fade := clampf(1.0 - below / 160.0, 0.0, 1.0)
	var width := 15.0 * (0.6 + 0.4 * fade)
	_draw_ellipse(w, Vector2(0, below), width, width * 0.28, Color(0, 0, 0, 0.32 * fade))


## How far below the feet the ground is, or -1 if there is none within reach.
static func _ground_distance(w: Wizard) -> float:
	var query := PhysicsRayQueryParameters2D.create(w.global_position + Vector2(0, -2),
		w.global_position + Vector2(0, 200))
	query.collision_mask = 1
	var hit := w.get_world_2d().direct_space_state.intersect_ray(query)
	return hit["position"].y - w.global_position.y if not hit.is_empty() else -1.0


static func _draw_ellipse(w: Wizard, at: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(at + Vector2(cos(TAU * i / 20.0) * rx, sin(TAU * i / 20.0) * ry))
	w.draw_colored_polygon(points, color)
