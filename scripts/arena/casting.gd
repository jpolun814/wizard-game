class_name Casting
extends RefCounted

## What happens when a wizard's stroke has been read, the person's or a brain's: the same rules for
## both. The place or the spell may refuse it, it is paid for, and
## then it goes off. A stroke that means nothing is a misfire. Reached as `arena.casting`. What
## tells a person that a cast came to nothing is said at the
## pointer; a rival's wizard has nobody to tell.

## Told to anyone who watches (an AI wizard learns what its rivals cast): a wizard has cast a spell,
## from where, aimed which way.
signal cast_made(spell: String, origin: Vector2, aim: float, caster: Wizard)

const PERFECT := 0.95  # accuracy a cast needs for the flourish
const MISFIRE_COST := 10.0

var arena: Arena


func _init(owner_arena: Arena) -> void:
	arena = owner_arena


## True for a person whose wizard the dedicated server plays: what tells them a cast came to
## nothing is sent to their machine, since the server has no screen of theirs.
func is_remote(wizard: Wizard) -> bool:
	return Net.netserver and wizard.brain == null and wizard.peer != 0


## The same words and puffs a person gets at their own pointer, sent to a person's machine
## (`Arena.told`). `kind` is "misfire", "said" (text, color, sound, size), "alarm" (the stamina bar
## flares), "message" (the book's line at the top), "reveal" (a chant shows `text`, what it names)
## "dowse" (the arrow of the Chant of Dowsing) or "refused" (nothing to show). It goes with the tick
## of the record it answers and the number a cast of it would have had, so that their machine knows
## which cast came to nothing.
func tell(wizard: Wizard, kind: String, text := "", color := Color.WHITE, sound := false,
	size := 0.9) -> void:
	if Net.netserver and wizard.brain == null:
		print("server: told %s: %s %s" % [wizard.name, kind, text])
	if is_remote(wizard) and Net.is_here(wizard.peer):  # (not to a machine without this scene yet)
		arena.told.rpc_id(wizard.peer, kind, text, color, sound, size,
			CastSpawn.record_tick(wizard.peer), wizard.casts_made + 1)


## What a person's machine does when told (see `tell`).
func told(kind: String, text: String, color: Color, sound: bool, size: float, tick: int,
	number: int) -> void:
	if kind in ["misfire", "said", "alarm", "refused"]:
		arena.casts.reject_predicted(tick, number)  # (the server did not cast what was cast here ahead)
	match kind:
		"misfire":
			misfire_puff()
		"said":
			_say(text, color, arena.get_global_mouse_position() + Vector2(0, -22), arena.player,
				sound, size)
		"alarm":
			if arena.hud != null:
				arena.hud.stamina_bar.alarm()
			if arena.is_in_group(&"world"):
				arena.state.stats.miss()  # (a person's count is kept on their own machine)
		"message":
			arena.hud.show_message(text, color)
		"reveal":
			arena.revealed[text] = true  # (said once, it holds: the server keeps the ledger)
			arena.player.ledger.settle(text)
		"dowse":
			arena.rituals.dowse()


## The server dropped the stroke it was reading for this person (a blow broke it): the one drawn
## here is dropped, and a cast made ahead of a record the server had not yet read never was.
func broken(applied: int) -> void:
	arena.caster.clear_stroke()
	arena.casts.reject_after(applied)


## The person's stroke has been read.
func by_person(spell: String, targeting: String, origin: Vector2, aim: float,
	info: Dictionary) -> void:
	if not SpellTargets.decides():
		predict(spell, targeting, origin, aim, info)
		return
	by(spell, targeting, origin, aim, info, arena.player)
	if not arena.player.ledger.knows_spell(spell):
		misfire_puff()  # a spell whose page has not been found is a shape that matches nothing


## The person's stroke, read on their own machine while the dedicated server casts it: the same
## spell is made here at once, paid for as the server will pay, and the server's cast then takes
## its place (see CastSpawn.predict). Everything that can say no is the server's to say (a spell
## it refuses, or cannot pay for, is told to this machine as `tell` does, and what was made here
## goes), and the cases that need the server's own state (a tether, a Necromancy page) wait for it.
func predict(spell: String, targeting: String, origin: Vector2, aim: float,
	info: Dictionary) -> void:
	var wizard := arena.player
	if wizard.dead or wizard.fainted or wizard.is_frozen() or not wizard.ledger.knows_spell(spell):
		return
	if not _refusal(spell, info, aim, origin, wizard).is_empty():
		return
	var spell_data: Spell = SpellData.spells[spell]
	var cost := spell_data.cost_at(info, Caster.level_for(wizard.ledger.level(spell), info))
	if spell_data.pays_max() or Leech.held_by(arena.get_tree(), wizard) != null:
		return
	if wizard.stamina < cost and wizard.infinite_time <= 0.0:
		return
	if wizard.infinite_time <= 0.0:
		# (what `WizardBody.spend` takes: it leaves a person's own copy alone, the server pays
		# for it and the snapshot says so; here the same sum is made ahead of it)
		wizard.stamina = maxf(wizard.stamina - cost, 0.0)
		wizard.since_spend = 0.0
	wizard.last_spell = spell
	# (the body is the server's to turn: the gem is asked where its cast will have it)
	info["turned"] = WizardStance.turned_after(wizard,
		SpellCast.turns_to(spell_data, origin, aim, wizard, info.get("pen", Vector2.INF)))
	info["gem"] = WizardStance.launch_tip(wizard, info["turned"])
	info["feet"] = wizard.global_position  # for what rises where they stand
	_name_whom(spell, info, origin, wizard)
	info["number"] = wizard.casts_made + 1
	var luck := arena.state.dice.luck_of(String(wizard.name), wizard.casts_made)
	arena.casts.predict(spell, targeting, origin, aim, info, wizard, luck)


## A golem that had no room to stand up in says so to whoever's wizard it was.
func say_too_big(wizard: Wizard) -> void:
	if wizard == arena.player or is_remote(wizard):
		_say(FormBody.TOO_BIG, Color(0.75, 0.75, 0.82), wizard.center() + Vector2(0, -60), wizard,
			true)


## A wizard's stroke has been read. It pays for the spell first.
func by(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard: Wizard) -> void:
	if not is_instance_valid(wizard):
		return
	if wizard.dead:
		tell(wizard, "refused")
		return
	var person := wizard == arena.player
	if person or is_remote(wizard):
		# (the staff is thrust out for a stroke that comes to nothing as well)
		WizardShow.play_cast_release(wizard)
	if not wizard.ledger.knows_spell(spell):
		tell(wizard, "misfire")  # (a person at their own machine gets this from by_person)
		return
	if wizard.fainted or wizard.is_frozen():
		tell(wizard, "refused")  # (their machine may not know it yet, and have cast ahead)
		return
	var label_at := arena.get_global_mouse_position() + Vector2(0,
		-22) if person else wizard.center() + Vector2(0, -60)
	var refusal: Dictionary = _refusal(spell, info, aim, origin, wizard)
	if refusal.get("misfire", false):
		WizardBody.drain(wizard, MISFIRE_COST)  # (a stroke over nothing is a misfire)
	if not refusal.is_empty():
		if person or is_remote(wizard):
			_say(refusal["text"], refusal["color"], label_at, wizard, refusal["sound"])
		return
	var spell_data: Spell = SpellData.spells[spell]
	var cost := spell_data.cost_at(info, Caster.level_for(wizard.ledger.level(spell), info))
	if not spell_data.pays_max():
		var tether := Leech.held_by(arena.get_tree(), wizard)
		# on a tether, a share of it falls on the other end
		if tether != null and is_instance_valid(tether.target):
			info = info.duplicate()
			# (said to every machine with the cast: the tether may have snapped on one and not yet on
			# another; with what they pay, so that the two parts are always the one price)
			var theirs := cost * tether.share()
			info["leeched"] = {"by": String(tether.target.name), "pays": theirs}
			cost -= theirs
	var color := spell_data.glow()
	var paid := WizardBody.pay_max(wizard,
		cost) if spell_data.pays_max() else WizardBody.spend(wizard, cost)
	if not paid:
		# Blood is never spent to the last drop. Said to whoever the wizard is, not only to a person.
		_say("Not enough max stamina" if spell_data.pays_max() else "Not enough stamina",
			Color("#ff8080"), label_at, wizard, true, 1.15)
		if person and arena.hud != null:
			# the bar flares red: the shape was right, there was not enough to cast it
			arena.hud.stamina_bar.alarm()
		tell(wizard, "alarm")
		if person and arena.is_in_group(&"world"):
			arena.state.stats.miss()
		return
	wizard.last_spell = spell
	if Net.netserver and wizard.brain == null:
		print("server: %s casts %s from %s" % [wizard.name, spell, origin])
	var toward := SpellCast.turns_to(spell_data, origin, aim, wizard, info.get("pen", Vector2.INF))
	WizardShow.show_cast(wizard, spell, toward)
	cast_made.emit(spell, origin, aim, wizard)
	# the way the body is turned as it casts, and where the staff's gem is with it so: every machine
	# shows the shot coming out of this place (its own wizard may not have turned yet, and would cut
	# the shot's picture off at a gem on the other side of the body)
	info["turned"] = WizardStance.turned(wizard)
	info["gem"] = WizardStance.launch_tip(wizard)
	info["feet"] = wizard.global_position  # for what rises where they stand
	_name_whom(spell, info, origin, wizard)
	if person:
		FloatText.spawn(arena, label_at, spell, color.lightened(0.25), 0.9)
		if info.get("accuracy", 0.0) >= PERFECT:
			_flourish(color)
	_everywhere(spell, targeting, origin, aim, info, wizard)
	var shade := ShadowSelf.of(arena, wizard)
	if shade != null and spell != "Shadow Cast":
		shade.hear(spell, targeting, origin, aim, info)


## A wizard's shadow casts what they cast half a second ago, the same way: aimed the same, put on
## the same spot, and from the shadow where the spell comes from its caster. Nothing is paid. A
## copy that finds no one, or has no place, comes to nothing and says nothing.
func copy(shade: ShadowSelf, spell: String, targeting: String, origin: Vector2, aim: float,
	info: Dictionary) -> void:
	info.erase("leeched")  # (the tether was charged by the spell it copies)
	var reach: String = SpellData.spells[spell].strikes.get("by", "")
	if reach in ["front", "spray"]:
		# what comes out of the caster was drawn beside them: it is drawn beside the shadow
		origin += shade.global_position - (info.get("feet", shade.global_position) as Vector2)
	var toward := SpellCast.turns_to(SpellData.spells[spell], origin, aim, shade)
	if toward != 0.0:
		shade.facing = toward
	info["facing"] = shade.facing  # (every machine turns the shadow as it makes the copy)
	info["turned"] = WizardStance.turned(shade)
	info["gem"] = WizardStance.launch_tip(shade)
	info["feet"] = shade.global_position
	if not _refusal(spell, info, aim, origin, shade).is_empty():
		return
	_name_whom(spell, info, origin, shade)
	_everywhere(spell, targeting, origin, aim, info, shade)


## Why this cast does not go off, as {text, color, sound}: the place forbids it (no ground to work
## on in the sky, no fire under the sea), or it finds no one to
## aim at. Nothing is paid then. An empty dictionary means nothing is wrong.
func _refusal(spell: String, info: Dictionary, aim: float, origin: Vector2,
	wizard: Wizard) -> Dictionary:
	var data: Spell = SpellData.spells.get(spell)
	var needs := data.requires if data != null else ""
	if needs == "ceiling" and arena.spawner.shapes.icicle_spots(info).is_empty():
		return {"text": "No ceiling", "color": Color("#dff6ff"), "sound": true}
	if needs == "ground_under" and not _has_ground_under(info["line"], wizard):
		return {"text": "Misfire", "color": Color(0.75, 0.75, 0.82), "sound": true}
	var limit := SpellLimits.refusal(wizard, spell)
	if limit == FormBody.TOO_BIG:
		return {"text": limit, "color": Color(0.75, 0.75, 0.82), "sound": true}
	if limit != "":
		return {"text": limit, "color": Color("#ffb86b"), "sound": true}
	return _finds_nothing(needs, aim, origin, wizard)


## Whether anything solid lies under the middle of a line drawn, for what has to lie on the ground.
func _has_ground_under(line: PackedVector2Array, wizard: Wizard) -> bool:
	var middle: Vector2 = SpellCast.middle_of(line)
	var world := wizard.get_world_2d()
	# (a look that hits nothing ends where its reach does, so two reaches then differ)
	return (SpellTargets.solid_below(world, middle)
			== SpellTargets.solid_below(world, middle, SpellTargets.DEEPEST))


## The same for a spell that must find someone or something and does not.
func _finds_nothing(needs: String, aim: float, origin: Vector2, wizard: Wizard) -> Dictionary:
	match needs:
		"blood_target":
			if AimedSpells.blood_target(arena.get_tree(), origin) == null:
				# nothing is paid for a cut that finds no one
				return {"text": "Aim at someone", "color": Color("#ff9a9a"), "sound": false}
		"leech_target":
			if Leech.pick(arena.get_tree(), wizard, aim) == null:
				# nothing is paid for a tether that finds no one
				return {"text": "Aim at someone", "color": Color("#ff9a9a"), "sound": false}
		"hound_target":
			if Hound.pick(arena.get_tree(), wizard, wizard.global_position) == null:
				return {"text": "Nothing left to find.", "color": Color("#ffe9a0"), "sound": true}
		"slam_sight":
			# (a shadow's copy lands where its caster's did, whether or not the shadow can see there)
			if not wizard is ShadowSelf and not Slam.in_sight(wizard, origin):
				return {"text": "Misfire", "color": Color(0.75, 0.75, 0.82), "sound": true}
		"doll_target":
			if VoodooDoll.pick(arena.get_tree(), wizard, origin) == null:
				return {"text": "Misfire", "color": Color(0.75, 0.75, 0.82), "sound": true,
					"misfire": true}
	return {}


## Who a spell is for, where the machine that casts decides it: said with the cast, so every machine
## makes it for the same one.
func _name_whom(spell: String, info: Dictionary, origin: Vector2, wizard: Wizard) -> void:
	if spell == "Eagle":
		info["rider"] = Eagle.pick(arena.get_tree(), info.get("line", PackedVector2Array()))
	elif spell == "Slam":
		# (said with the cast, so the wind gathers in one place on every machine)
		info.merge(Slam.choose(wizard, origin), true)
	elif spell == "Voodoo Doll":
		var of := VoodooDoll.pick(arena.get_tree(), wizard, origin)
		info["of"] = String(of.name) if of is Wizard else ""
		# (a creature has no name every machine shares: it is told by where it stands)
		info["of_at"] = SpellTargets.center_of(of) if of != null else Vector2.INF


func _say(text: String, color: Color, at: Vector2, wizard: Wizard, sound: bool,
	size := 0.9) -> void:
	if is_remote(wizard):
		tell(wizard, "said", text, color, sound, size)
		return
	FloatText.spawn(arena, at, text, color, size)
	if sound:
		Sfx.cue("casting", "misfire", wizard.center(), -6.0)


## A cast goes off on every machine of a network game, sent by the one that drives the wizard: the
## same spell in the same place, with the same throw of the dice
## for whatever it scatters. Each machine then decides what it does to the wizards that machine
## drives.
func _everywhere(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard: Wizard) -> void:
	info["number"] = wizard.casts_made + 1  # (what it makes has the same name on every machine)
	var luck := arena.state.dice.luck_of(String(wizard.name), wizard.casts_made)
	if Net.server_drives:
		casts_to_persons(spell, targeting, origin, aim, info, wizard, luck)
		return
	Net.send(arena, &"spawn_seen", [spell, targeting, origin, aim, info, String(wizard.name), luck])
	arena.state.dice.cast(luck)
	arena.spawn_spell(spell, targeting, origin, aim, info, wizard)


## Under the dedicated server a cast is one spawned node (see CastSpawn): it runs the recipe here
## too, so nothing else is done for it.
func casts_to_persons(spell: String, targeting: String, origin: Vector2, aim: float,
	info: Dictionary, wizard: Wizard, luck: int) -> void:
	arena.casts.spawn_cast(spell, targeting, origin, aim, info, wizard, luck)


## Whether a machine may say a cast for a wizard: only the one that drives it. On the dedicated
## server that is the server itself, so a person's machine that says a cast for anyone is not
## believed.
static func may_cast_for(wizard: Wizard, sender: int) -> bool:
	return wizard.get_multiplayer_authority() == sender


## Another machine's cast arrives: only the machine that drives a wizard casts for it.
func seen(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard_name: String, luck: int) -> void:
	var wizard := arena.get_node_or_null(NodePath(wizard_name)) as Wizard
	if wizard == null or not may_cast_for(wizard, arena.multiplayer.get_remote_sender_id()):
		return
	arena.state.dice.cast(luck)
	arena.spawn_spell(spell, targeting, origin, aim, info, wizard)


## The person drew a stroke that means nothing.
func misfire() -> void:
	WizardBody.drain(arena.player, MISFIRE_COST)
	misfire_puff()


## A brain's wizard drew a stroke that means nothing: it pays what a person pays (no word is drawn:
## no person reads it).
func misfire_by(wizard: Wizard) -> void:
	if not is_instance_valid(wizard) or wizard.dead:
		return
	WizardBody.drain(wizard, MISFIRE_COST)
	Sfx.cue("casting", "misfire", wizard.center(), -6.0)
	tell(wizard, "misfire")


## What a shape or a chant that means nothing does: a puff, a sound and one word, so a player with
## the sound off still knows.
func misfire_puff() -> void:
	if arena.is_in_group(&"world"):
		arena.state.stats.miss()  # a stroke that matched nothing is a try that did not go off
	var at := arena.get_global_mouse_position()
	Sfx.cue("casting", "misfire", arena.player.center())
	Fx.burst(arena, at, Color(0.6, 0.6, 0.65), 8, 80.0, 0.3)
	# for a player with the sound off
	FloatText.spawn(arena, at + Vector2(0, -22), "Misfire", Color(0.75, 0.75, 0.82), 0.9)


## A perfect cast: a ring of the school's light opens round the wizard, sparks fly off it and a gold
## "Perfect" rises.
func _flourish(color: Color) -> void:
	var at: Vector2 = arena.player.center()
	# A ring of light in the school's color, opening round the wizard. It is a white texture, so the
	# tint is the school's.
	var ring := Sprite2D.new()
	ring.texture = Fx.tex("circle_03")
	ring.material = Fx.additive()
	ring.modulate = color.lightened(0.35)
	ring.position = at
	ring.z_index = 8
	ring.scale = Vector2.ONE * (30.0 / Fx.TEX_SIZE)
	arena.add_child(ring)
	var open := arena.create_tween().set_parallel(true)
	open.tween_property(ring, "scale", Vector2.ONE * (150.0 / Fx.TEX_SIZE),
		0.45).set_ease(Tween.EASE_OUT)
	open.tween_property(ring, "modulate:a", 0.0, 0.45)
	open.chain().tween_callback(ring.queue_free)
	Fx.burst(arena, at, color.lightened(0.6), 14, 170.0, 0.5, true, "star_04")
	FloatText.spawn(arena, at + Vector2(0, -52), "Perfect", Color("#ffe27a"), 1.0)
	Sfx.cue("casting", "rustle", at, -6.0)
