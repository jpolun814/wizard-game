class_name MatchStats
extends RefCounted

## What the person at this machine did in the match so far (the match's own: `state.stats`; a body
## finds it through its world, see `of`), kept to be shown when they fall: damage dealt and taken,
## kills, the spells learned, cast and
## missed, each sampled every few seconds so that it can be drawn as a line over time. It lives for
## the whole match (every world of it) and is begun
## afresh with the first world.
##
## Damage is credited to whoever struck: a spell or a skeleton says who it belongs to just before it
## hurts (see `strike`), and the body that takes the
## blow reports how much it really took (see `hit`). Damage from the ground itself (lava, rocks,
## bites) belongs to no one.

const SAMPLE_EVERY := 2.0  # seconds between two points of a chart

var me: Wizard                 # the person at this machine
var seconds := 0.0             # how long they have been in the match
var dealt := 0.0
var taken := 0.0
var kills := 0
var casts := 0
# strokes that matched nothing, and spells that were too costly to cast
var misses := 0
var cast_by_spell := {}        # spell name -> times cast
var damage_by_school := {}     # school -> damage dealt
var accuracy_total := 0.0      # the sum of how well each spell was drawn, for its average
var killed: Dictionary = {}    # ids of the bodies already counted as a kill
var series: Array[Dictionary] = []  # {"t", "dealt", "taken", "known", "casts", "misses", "kills"}
var finished := false          # the match is over, so the clock stops
# [biome, seconds into the match] for each world entered, for the Chronicle's graph
var world_starts: Array = []
var recorded := false          # the Chronicle already has this match
var place := 0                 # where the person came, as the Chronicle has it; 0 while still in
var _clock := 0.0
var _by: Wizard                # who is striking, for the blow that is about to land
var _by_class := ""            # what struck, for the match recorder
var _by_school := ""           # the school of that blow, "" for one of none (a punch)


## The stats of the match the node is in (through the world it stands in), or, for a node standing
## in none, a blank one that is thrown away: nothing is kept for it.
static func of(node: Node) -> MatchStats:
	var arena := Arena.of(node)
	if arena == null:
		return MatchStats.new()
	MatchHost.hold_state(arena)
	return arena.state.stats


## A new match: everything is forgotten.
func begin(person: Wizard, state: MatchState) -> void:
	me = person
	seconds = 0.0
	dealt = 0.0
	taken = 0.0
	kills = 0
	casts = 0
	misses = 0
	cast_by_spell = {}
	damage_by_school = {}
	accuracy_total = 0.0
	killed = {}
	series = []
	finished = false
	recorded = false
	place = 0
	world_starts = []
	_clock = 0.0
	_by = null
	_enter_world(state)
	_sample()


## The next world of the same match: the person's new body takes the place of the old, and the
## counts go on.
func carry_on(person: Wizard, state: MatchState) -> void:
	me = person
	_enter_world(state)


## Notes that the person has come into a new world, and when.
func _enter_world(state: MatchState) -> void:
	world_starts.append([state.current_biome(), int(seconds)])


## Counts the time, and adds a point to every chart now and then.
func tick(delta: float) -> void:
	if not is_instance_valid(me) or me.dead or finished:
		return
	seconds += delta
	_clock += delta
	if _clock >= SAMPLE_EVERY:
		_clock = 0.0
		_sample()


func _sample() -> void:
	series.append({"t": seconds, "dealt": dealt, "taken": taken, "known": pages_known(),
		"casts": casts, "misses": misses, "kills": kills})


## A last point at this very moment, so that a chart runs right up to the end.
func close() -> void:
	_sample()


## The match is won: the clock stops where it is, and the charts end there.
func finish() -> void:
	if not finished:
		_sample()
		finished = true


## How many pages the person's book holds: spells and incantations both.
func pages_known() -> int:
	if not is_instance_valid(me):
		return 0
	return me.ledger.count()


## The wizard a thing belongs to: a wizard, or whoever cast a spell or raised a skeleton. Null for a
## thing that belongs to no one.
static func owner_of(thing: Variant) -> Wizard:
	if not is_instance_valid(thing):
		# (it may be a node that has been freed since, so it is asked about before it is used)
		return null
	if thing is Wizard:
		# (what a shadow does is its caster's doing, and its caster may have left the world)
		var who: Variant = (thing as ShadowSelf).master if thing is ShadowSelf else thing
		return who if is_instance_valid(who) else null
	if thing is Mob:
		return owner_of((thing as Mob).master)
	var caster = thing.get("caster")
	if is_instance_valid(caster) and caster is Node:
		return owner_of(caster)
	if thing.has_meta("caster"):
		return owner_of(thing.get_meta("caster"))
	return null


## The next blow that lands is struck by whoever this thing belongs to, with a spell of this school.
func strike(by: Node, school := "") -> void:
	_by = owner_of(by)
	_by_school = school
	_by_class = (String(by.get_script().get_global_name()) if is_instance_valid(by)
		and by.get_script() != null else "")


## True when no blow is waiting to be credited to anyone: it has been used, or the one who was to be
## credited is gone.
func last_striker_is_cleared() -> bool:
	return not is_instance_valid(_by)


## A wizard this machine drives loses this much to a blow. Counted, and put in the play log, before
## it is known whether they fall of it: a fall ends the person's match, which is written down there
## and then.
func took(victim: Wizard, amount: float) -> void:
	MatchRecorder.blow(victim, _by if is_instance_valid(_by) else null, _by_class, amount)
	if victim == me:
		taken += amount
	else:
		_tell_person(victim, &"_took_a_blow", [amount])


## A body this machine drives has taken a blow of this much. Credited to whoever struck it (if
## anyone).
func hit(victim: Node, amount: float) -> void:
	# (the one who struck last may be gone with the world it was in: a blow at the start of the next
	# has no striker)
	var striker: Wizard = _by if is_instance_valid(_by) else null
	var striker_class := _by_class
	var school := _by_school
	strike(null)
	if amount <= 0.0:
		return
	if striker == null or striker == victim:
		return
	# only a wizard felled is a kill: skeletons, whether the graveyard's or raised, are not counted
	var felled: bool = victim is Wizard and victim.dead
	if not striker.is_likeness():
		credit(striker, victim, amount, school, felled)
	elif Blows.is_everyones(victim):
		# Their own machine keeps what they have dealt, and their Stitch. It is told once, by the
		# machine that drives the body struck: no other knows what the blow took.
		var there := striker.get_multiplayer_authority()
		if Net.is_here(there):
			striker.rpc_id(there, &"_struck_one_elsewhere", String(victim.name), amount, school,
				striker_class, felled)


## A blow this machine's wizard landed, wherever the body it struck is driven.
func credit(striker: Wizard, victim: Node, amount: float, school: String, felled: bool) -> void:
	# a Stitch pays a little for every blow its wizard lands, whoever that wizard is
	striker.mending.landed()
	if striker != me:
		_tell_person(striker, &"_dealt_a_blow", [amount, school, felled])
		return
	count_dealt(amount, school)
	if felled and is_instance_valid(victim) and not killed.has(victim.get_instance_id()):
		killed[victim.get_instance_id()] = true
		kills += 1


## Damage the person at this machine dealt.
func count_dealt(amount: float, school: String) -> void:
	dealt += amount
	if school != "":
		damage_by_school[school] = float(damage_by_school.get(school, 0.0)) + amount


## The dedicated server drives every person's wizard, and their own machine keeps their stats: it is
## told what the server has seen them do.
static func _tell_person(wizard: Wizard, method: StringName, what: Array) -> void:
	if Net.server_drives and Net.is_host() and wizard.peer != 0 and Net.is_here(wizard.peer):
		wizard.callv(&"rpc_id", [wizard.peer, method] + what)


## The person cast a spell.
func cast(spell: String, accuracy: float) -> void:
	casts += 1
	cast_by_spell[spell] = int(cast_by_spell.get(spell, 0)) + 1
	accuracy_total += clampf(accuracy, 0.0, 1.0)


## A stroke matched nothing, or a spell could not be paid for.
func miss() -> void:
	misses += 1


## How well the spells that went off were drawn, on average, from 0 to 1.
func average_accuracy() -> float:
	return accuracy_total / float(casts) if casts > 0 else 0.0


## The match as it will be kept in the Chronicle: small, plain numbers and names, so each match
## takes only a little room in the file.
## `place` is where the person came (1 won) among `of_total` wizards.
func summary(place: int, of_total: int, state: MatchState) -> Dictionary:
	close()
	var worlds: Array = []
	for at in range(state.stage + 1):
		worlds.append(state.biome_of(at))
	var spells: Array = []
	for spell: String in cast_by_spell:
		spells.append([spell, int(cast_by_spell[spell])])
	spells.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var strongest := ""
	var most := 0.0
	for school: String in damage_by_school:
		if float(damage_by_school[school]) > most:
			most = float(damage_by_school[school])
			strongest = school
	return {
		"when": int(Time.get_unix_time_from_system()), "place": place, "field": of_total,
		"seconds": int(seconds), "worlds": worlds, "seed": state.seed_base,
		"kills": kills, "dealt": int(dealt), "taken": int(taken), "stages": world_starts.duplicate(),
			"casts": casts, "misses": misses, "accuracy": snappedf(average_accuracy(), 0.01),
			"pages": pages_known(),
		"favourites": spells.slice(0, 3), "school": strongest,
		"online": Net.online(), "level": state.current_level(),
		"dealt_line": _line("dealt"), "taken_line": _line("taken"),
	}


## A running total from the charts, thinned to 24 points whatever the length of the match.
func _line(key: String) -> Array:
	var out: Array = []
	if series.is_empty():
		return out
	for k in 24:
		out.append(int(series[roundi(k * (series.size() - 1) / 23.0)][key]))
	return out
