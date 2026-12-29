class_name PortalField
extends Node2D

## The portal world's portals. Every INTERVAL seconds a handful open on the ground (the ring opens),
## stay open for LIFETIME, and close (the ring shuts). Anyone who steps
## into one comes out of another that is open. Which open, where and how many all come from the
## world's seed and age, so every
## machine of a match sees the same portals at the same moment. The first wave is never fewer than
## two; each later one brings none to eight, spread from one end of the world to the other.
## Some hang in the air, but the first of every wave stands on the ground and some of the rest can
## be jumped to, so there is always a way in.
## Each portal has a color of its own: no two that are open at once share a hue.
## Every portal leads to one portal and always the same one (owner, 2026-11-21): the portals of a
## wave are joined in pairs, first to second, third to
## fourth, and they open and close together, so a pair is always both open. A wave's odd portal out
## leads to the wave's first (and the first does not lead
## back to it). Should a partner not be open (a lone portal, or one the spacing dropped), the way
## out is any other open portal, as it used to be.

signal carried(body: Node2D)  # someone has gone in at one and come out of another

const INTERVAL := 5.0
const LIFETIME := 15.0     # three intervals
# a portal hung no higher than this above the ground can be reached by jumping
const JUMPABLE := 90.0
const HIGHEST := 200.0     # and the highest one hangs this high
const FIRST_WAVE := 2
const MOST_NEW := 8
const COOLDOWN := 1.0      # seconds before whoever came out may go in again
const SHOT_REACH := Vector2(26.0, 34.0)  # how near the middle of a portal a shot has to be to go in
const SHOT_COOLDOWN := 0.4  # seconds before a shot that came out may go in again
const SPACING := 90.0      # the least distance between two open portals
const HUES := 24           # as many as can be open at once (three waves of eight)
# seconds the walls' age may run ahead of the world's, which the portals go by (they begin together;
# measured 0.15 at most)
const CLOCK_SLACK := 1.0

var seed_value := 0
var seconds := 0.0         # the world's age: the world sets it each frame
var floors: PackedInt32Array
var tile := 32.0
var margin := 40           # columns at either end of the world where none open
var walls: ClosingWalls    # the last world's, which no portal may be past (null: none close)

var stable := false        # the match is decided: the portals carry no one any more
var _open := {}            # portal id -> FieldPortal
var _recent := {}          # body -> seconds left before it may go in again
var _had_rivals := false   # more than one wizard has stood in this world
var _since_count := 0.0
var _waves: Array = []     # each wave's portals as settled, from the first
var _hurry := 1.0          # the match's when they were settled: the walls move by it


func _ready() -> void:
	add_to_group("portal_fields")


func _physics_process(delta: float) -> void:
	_sync()
	_since_count += delta
	if _since_count >= 0.5 and not stable:
		_since_count = 0.0
		var standing := SpellTargets.standing(get_tree()).size()
		if standing > 1:
			_had_rivals = true
		elif _had_rivals:
			stable = true  # someone has won
	for body in _recent.keys():
		_recent[body] -= delta
		if _recent[body] <= 0.0 or not is_instance_valid(body):
			_recent.erase(body)
	_carry_shots()


## How many portals the wave that opens at this number brings.
func wave_size(wave: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + wave * 7919
	if wave == 0:
		return FIRST_WAVE + rng.randi_range(0, 1)
	return rng.randi_range(0, MOST_NEW)


## Every portal that is open at a time, as {"id", "wave", "x", "born", ...}, found from the seed
## alone.
func schedule(age: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var newest := floori(age / INTERVAL)
	if walls != null and walls.state.hurry != _hurry:  # (an AI tool has hurried the walls since)
		_hurry = walls.state.hurry
		_waves.clear()
	# a wave's portals, and their partners, are settled once and for all: see _settle
	while _waves.size() <= newest:
		_waves.append(_settle(_waves.size()))
	for wave in range(maxi(0, newest - _waves_open() + 1), newest + 1):
		out.append_array(_waves[wave])
	return out


## How many waves are open at a time.
func _waves_open() -> int:
	return int(LIFETIME / INTERVAL)


## What a wave brings, judged against the earlier waves still open as it opens, so the answer is the
## same for as long as it is open, whenever a machine asks.
func _settle(wave: int) -> Array[Dictionary]:
	var older: Array[Dictionary] = []
	for earlier in range(maxi(0, wave - _waves_open() + 1), wave):
		older.append_array(_waves[earlier])
	return _paired(_spread(_scatter(wave), older))


## Where a wave's portals would open, before any is dropped for room.
func _scatter(wave: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 17 + wave * 104729
	var count := wave_size(wave)
	# every wave gets a stretch of the world to each portal, in an order the seed shuffles: they are
	# spread from one end to the other
	var strips: Array[int] = []
	for k in count:
		strips.append(k)
	for k in range(count - 1, 0, -1):
		var swap := rng.randi_range(0, k)
		var kept := strips[k]
		strips[k] = strips[swap]
		strips[swap] = kept
	var span := _columns(wave)
	var first := span.x
	var last := span.y
	for k in count:
		var share := maxi((last - first + 1) / count, 1)
		var low := first + strips[k] * share
		var column := rng.randi_range(low, mini(low + share - 1, last))
		var chance := rng.randf()
		var lift := 0.0
		# the first of a wave stands on the ground; of the others, half hang in the air
		if k > 0 and chance > 0.5:
			lift = rng.randf_range(40.0, JUMPABLE) if chance < 0.75 else rng.randf_range(JUMPABLE + 30.0,
				HIGHEST)
		out.append({"id": _id_of(wave, k), "wave": wave, "x": (column + 0.5) * tile,
			"born": wave * INTERVAL, "column": column, "lift": lift})
	return out


## The first and last column a wave's portals may open in: clear of the ends of the world and,
## where walls close in, of where they will be when the wave shuts, as far inside them as the
## wizards of the AI keep.
func _columns(wave: int) -> Vector2i:
	var span := Vector2i(margin, floors.size() - margin - 1)
	if walls == null:
		return span
	var shuts := wave * INTERVAL + LIFETIME + CLOCK_SLACK
	span.x = maxi(span.x, ceili((walls.safe_left_at(shuts) + ClosingWalls.MARGIN) / tile - 0.5))
	span.y = mini(span.y, floori((walls.safe_right_at(shuts) - ClosingWalls.MARGIN) / tile - 0.5))
	return span


## Each portal's partner: the id of the portal it leads to ("partner", -1 for none).
func _paired(list: Array[Dictionary]) -> Array[Dictionary]:
	var by_wave := {}
	for portal in list:
		portal["partner"] = -1
		if not by_wave.has(portal["wave"]):
			by_wave[portal["wave"]] = []
		by_wave[portal["wave"]].append(portal)
	for wave in by_wave:
		var group: Array = by_wave[wave]
		for k in range(0, group.size(), 2):
			if k + 1 < group.size():
				group[k]["partner"] = group[k + 1]["id"]
				group[k + 1]["partner"] = group[k]["id"]
			elif group.size() > 1:
				group[k]["partner"] = group[0]["id"]
	return list


## A portal that would open on top of an older one is dropped, so two are never too close to tell
## apart. The first wave has nothing older, and all of it opens.
func _spread(list: Array[Dictionary], older: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for portal in list:
		var crowded := false
		for other in older + kept:
			if portal["wave"] > 0 and absf(other["x"] - portal["x"]) < SPACING:
				crowded = true
		if not crowded:
			kept.append(portal)
	return kept


func _id_of(wave: int, k: int) -> int:
	return wave * 8 + k


## The color of a portal: the hues are dealt round in turn, so the ones open together are all
## different.
static func tint_of(id: int) -> Color:
	# five is coprime to HUES (24): neighbors in time are far apart in hue
	var order := (id * 5) % HUES
	return Color.from_hsv(float(order) / HUES, 0.9, 1.0)


func open_portals() -> Array[FieldPortal]:
	var out: Array[FieldPortal] = []
	for id in _open:
		out.append(_open[id])
	return out


func _sync() -> void:
	var want := {}
	for entry in schedule(seconds):
		want[entry["id"]] = entry
	for id in _open.keys():
		if not want.has(id):
			_open[id].queue_free()
			_open.erase(id)
	for id in want:
		# (one settled anew, the walls having been hurried, opens where it now belongs)
		if _open.has(id) and _open[id].position.x != want[id]["x"]:
			_open[id].queue_free()
			_open.erase(id)
		if _open.has(id):
			_open[id].age = seconds - want[id]["born"]
			continue
		var entry: Dictionary = want[id]
		var portal := FieldPortal.new()
		portal.id = id
		portal.partner = entry["partner"]
		portal.tint = tint_of(id)
		portal.lifetime = LIFETIME
		portal.age = seconds - entry["born"]
		portal.lift = entry["lift"]
		portal.position = Vector2(entry["x"],
			floors[entry["column"]] * tile - Portal.RY - 4.0 - entry["lift"])
		portal.entered.connect(_on_entered)
		add_child(portal)
		portal.open()
		_open[id] = portal


## A shot that flies into a portal comes out of another one, flying the way it was going. (A shot is
## not a body, so the portal itself does not notice it.)
func _carry_shots() -> void:
	var portals := open_portals()
	if portals.size() < 2 or stable:
		return
	for shot in get_tree().get_nodes_in_group("shots"):
		if not shot is Node2D or _recent.has(shot) or not shot.has_method("heading"):
			continue
		for portal in portals:
			var offset: Vector2 = shot.global_position - portal.global_position
			if portal.is_closing() or absf(offset.x) > SHOT_REACH.x or absf(offset.y) > SHOT_REACH.y:
				continue
			var exit := exit_of(portal)
			if exit == null:
				break
			_recent[shot] = SHOT_COOLDOWN
			shot.global_position = exit.global_position + shot.heading() * 36.0
			shot.reset_physics_interpolation()
			break


## The portal that this one leads to: its partner, while that is open, and else any other that is
## open (null when none is).
func exit_of(portal: FieldPortal) -> FieldPortal:
	var partner: FieldPortal = _open.get(portal.partner)
	if partner != null and is_instance_valid(partner) and not partner.is_closing():
		return partner
	var others := open_portals().filter(func(p: FieldPortal) -> bool:
		return p != portal and not p.is_closing())
	if others.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	# (its number in the schedule, which every machine of a match has the same; using
	# `seconds * 10` let RTT jitter pick two different fallback exits thousands of px apart, #454)
	rng.seed = seed_value + portal.id * 7919
	return others[rng.randi_range(0, others.size() - 1)]


## Marks a body as just carried through a portal (e.g. after server reconciliation snapped it to
## an exit), so it does not immediately bounce back in on the next tick (#454).
func note_carried(body: Node2D) -> void:
	_recent[body] = COOLDOWN


## Someone stepped into a portal: they come out of another that is open, if there is one.
func _on_entered(portal: FieldPortal, body: Node2D) -> void:
	if _recent.has(body) or stable:
		return
	if body is Wizard and body.is_likeness():
		return  # another machine drives that wizard, and moves it through on its own copy of the portal
	var exit := exit_of(portal)
	if exit == null:
		return
	_recent[body] = COOLDOWN
	carried.emit(body)
	body.global_position = exit.global_position + Vector2(0.0, Portal.RY)
	body.reset_physics_interpolation()
	if body is CharacterBody2D:
		body.velocity = Vector2.ZERO
