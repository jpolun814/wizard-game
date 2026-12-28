class_name Interest
extends RefCounted

## What the dedicated server tells each person about the wizards and spells around them (Stage 4 of
## docs/handoff/29_authoritative_server.md). A person's screen shows a window of the world, and a
## modified client reads everything it is sent, so the server sends a wizard to a person only while
## that person's screen could show it: inside the window (and a margin, so it is already there when
## it walks in), not faded out by Sneak (unless the person's own Hex star is on it), not behind
## smoke or an eclipse, not in the dark where no light falls. These are the tests a brain's eyes
## use (`Eyes`), so a person and a brain see by one rule. A person who has fallen is sent what a
## living wizard they are watching would be sent.
##
## `seen` is worked out once for every snapshot (Net._physics_process) and read by the wizards'
## synchronizers (WizardNet.share), the snapshot's list of those shown, the creatures' feed and
## the casts' audience.

# seconds ahead the margin must cover: the delay a client draws others behind (two snapshot gaps),
# one snapshot gap, and the worst half round trip the game keeps (ping above 500 ms is a disconnect)
const DRAW_DELAY := float(NetSnapshot.DELAY_TICKS) / float(NetSnapshot.SIM_TICKS_PER_SECOND)
const SNAPSHOT_GAP := float(NetSnapshot.SEND_EVERY) / float(NetSnapshot.SIM_TICKS_PER_SECOND)
const HALF_TRIP := 0.25

## True on the dedicated server, which is the only place anything is held back
var active := false
## peer id -> that person's wizard in the world on show, as of the last snapshot
var persons := {}
## peer id -> {wizard name -> true}: the wizards that person is told about now, their own and the
## one they are watching included
var seen := {}
## peer id -> where the camera of a fallen person is, and whom it follows (the wizard's name)
var watch := {}

## peer id -> the name of the wizard whose window that person's Scrying Eye shows, chosen here
var scry := {}

## peer id -> the way (an angle) from that person's wizard to the wizard their Hunter's Mark points
## at: only the direction is ever sent, never a place
var hunt_dir := {}
var _margin := -1.0
var _hunts := {}  # peer id -> the physics frame their Hunter's Mark scent ends on
var _asked := {}  # peer id -> how many times a fallen person asked to watch the next wizard
var _last_why := {}  # "peer:name" -> last hide reason logged (#308 diagnostic)


## How far outside a screen a wizard is still sent: the fastest thing a spell throws goes this far
## in the time it takes a client to hear of it and draw it.
func margin() -> float:
	if _margin < 0.0:
		var fastest := 0.0
		for spell: Spell in SpellData.spells.values():
			fastest = maxf(fastest, float(spell.strikes.get("speed", 0.0)))
		_margin = fastest * (DRAW_DELAY + SNAPSHOT_GAP + HALF_TRIP)
	return _margin


## The wizard this person's screen follows: their own while it lives; once it has fallen, a living
## wizard the person chose by asking to watch the next (see `asked`). Their own when none is left.
func focus_of(peer: int, own: Wizard, arena: Arena) -> Wizard:
	if own == null or not own.dead:
		return own
	# (a seat's wizard: a creature that is a wizard is each machine's own, and is nobody to watch)
	var living := SpellTargets.standing(arena.get_tree()).filter(shared)
	if living.is_empty():
		return own
	return living[int(_asked.get(peer, 0)) % living.size()]


## A person's Hunter's Mark takes hold: for these seconds they are told the way to the wizard it
## points them to (`hunt_dir`), and only the way: the wizard is not sent, so a rival in smoke, in
## the dark or out of the window stays unseen.
func hunt(peer: int, seconds: float) -> void:
	_hunts[peer] = Engine.get_physics_frames() + int(seconds * float(NetSnapshot.SIM_TICKS_PER_SECOND))


## A fallen person asked to watch the next wizard.
func asked(peer: int) -> void:
	_asked[peer] = int(_asked.get(peer, 0)) + 1


## A person has gone: nothing more is kept for them.
func forget(peer: int) -> void:
	seen.erase(peer)
	watch.erase(peer)
	_asked.erase(peer)
	_hunts.erase(peer)


## True for a wizard that is told to the machines of a network game (a seat's: it has a
## synchronizer). A creature that is a wizard is each machine's own and is never named.
static func shared(wizard: Wizard) -> bool:
	return wizard.get_node_or_null("Sync") != null


## The part of the world this wizard's screen could show, and the margin round it.
func view_of(arena: Arena, focus: Wizard) -> Rect2:
	var half := Eyes.HALF
	var middle := focus.global_position + Eyes.REST
	var limits := arena.view_limits
	if limits.size != Vector2.ZERO:
		# the camera stops at the edge of the world, and the wizard walks on to the side of it
		var left := limits.position.x + half.x
		var right := limits.end.x - half.x
		var top := limits.position.y + half.y
		var bottom := limits.end.y - half.y
		middle.x = (left + right) * 0.5 if left > right else clampf(middle.x, left, right)
		middle.y = (top + bottom) * 0.5 if top > bottom else clampf(middle.y, top, bottom)
	return Rect2(middle - half, half * 2.0).grow(margin())


## True when what looks through this wizard's eyes may be told of another wizard: they are in the
## window, and nothing the world holds back hides them (Sneak and the Hex star, smoke and eclipse,
## the dark).
func shows(focus: Wizard, eyes: Eyes, view: Rect2, other: Wizard) -> bool:
	if other == focus:
		return true
	var why := ""
	if not other.visible and not other.faded_out and not other.swallowed:
		why = "not_visible(gone=%s)" % [other.gone]
	elif not view.has_point(other.center()):
		return false  # (outside window + margin: expected, no log)
	elif not WizardStatus.is_seen_by(other, focus):
		why = "faded"
	elif SpellTargets.sight_blocked(focus.get_tree(), focus.center(), other.center(), focus):
		why = "sight_blocked"
	elif eyes.light_level(other.center()) < Eyes.SEEN_UNLIT and not eyes.lit(other.center()):
		why = "dark"
	var key := "%s:%s" % [String(focus.name), String(other.name)]
	if why != "":
		if _last_why.get(key, "") != why:
			_last_why[key] = why
			print("interest: hide %s from %s (%s) focus=%s other=%s" % [
				other.name, focus.name, why, focus.center().round(), other.center().round()])
		return false
	if _last_why.has(key):
		_last_why.erase(key)
		print("interest: show %s to %s focus=%s other=%s" % [
			other.name, focus.name, focus.center().round(), other.center().round()])
	return true


## Works out, for each person here, which wizards they are told of, and where the camera of a fallen
## one is. `people` is peer id -> that person's wizard (null while it is not in this world).
func refresh(arena: Arena, people: Dictionary) -> void:
	persons = people
	seen = {}
	watch = {}
	var scry_before := scry
	scry = {}
	hunt_dir = {}
	var everyone := arena.get_tree().get_nodes_in_group("wizards").filter(shared)
	for peer: int in people:
		var own: Wizard = people[peer]
		var names := {}
		var focus := focus_of(peer, own, arena)
		if focus == null:
			seen[peer] = names
			continue
		var view := view_of(arena, focus)
		var eyes := Eyes.new(focus)
		for other: Wizard in everyone:
			if shows(focus, eyes, view, other):
				names[String(other.name)] = true
		names[String(own.name)] = true  # (a person is always told of their own)
		if int(_hunts.get(peer, 0)) > Engine.get_physics_frames() and not own.dead:
			var hunted := HuntersMark.nearest_other(arena.get_tree(), own.center(), own)
			if hunted != null:
				hunt_dir[peer] = own.center().angle_to_point(hunted.center())
		if not own.dead and arena.reveal.scryers.has(String(own.name)):
			var scried := _scried(scry_before.get(peer, ""), own, arena)
			if scried != null:
				scry[peer] = String(scried.name)
				var scried_view := view_of(arena, scried)
				var scried_eyes := Eyes.new(scried)
				for other: Wizard in everyone:
					if shows(scried, scried_eyes, scried_view, other):
						names[String(other.name)] = true
		seen[peer] = names
		if focus != own:
			watch[peer] = [String(focus.name), focus.global_position]


## The wizard a person's Scrying Eye keeps on: the one they had while it stands, else another living
## wizard by chance (the world's dice, as for anything left to chance). Null when none is left.
func _scried(was: String, own: Wizard, arena: Arena) -> Wizard:
	var others := SpellTargets.standing(arena.get_tree()).filter(
		func(w: Wizard) -> bool: return w != own and shared(w))
	for wizard: Wizard in others:
		if String(wizard.name) == was:
			return wizard
	if others.is_empty():
		return null
	return others[Dice.at(own).of(["scrying_eye", String(own.name)]).randi() % others.size()]


## True when the person at this peer may be told of this wizard now. Anywhere but the dedicated
## server everyone in the scene is told of everyone.
func tells(peer: int, wizard: Wizard) -> bool:
	# (a shadow is made on every machine by the cast that stood it, whoever can see it)
	if not active or wizard is ShadowSelf:
		return true
	return (seen.get(peer, {}) as Dictionary).has(String(wizard.name))


## The names of every wizard that has fallen, in the world on show: told to everyone, whatever they
## can see, since a match's end hangs on who is left.
static func fallen_in(arena: Arena) -> PackedStringArray:
	var out := PackedStringArray()
	for wizard: Wizard in arena.get_tree().get_nodes_in_group("wizards"):
		if wizard.dead and shared(wizard):
			out.append(String(wizard.name))
	return out


## On a person's machine: draws the likenesses the server named and no others, and lets fall the
## ones it says have fallen out of sight (nothing else tells this machine of a fall it cannot see).
## The person's own wizard is not a likeness to hide.
static func apply(arena: Arena, shown: PackedStringArray, fallen: PackedStringArray) -> void:
	for wizard: Wizard in arena.get_tree().get_nodes_in_group("wizards"):
		if not shared(wizard) or WizardNet.is_mine(wizard):
			continue
		var out := not shown.has(String(wizard.name))
		if out != wizard.out_of_sight:
			wizard.out_of_sight = out
			WizardShow.show_or_hide(wizard)
			print("client: %s out_of_sight=%s vis=%s faded=%s gone=%s swall=%s pos=%s net=%s" % [
				wizard.name, out, wizard.visible, wizard.faded_out, wizard.gone,
				wizard.swallowed, wizard.global_position.round(), wizard.net_position.round()])
		if not wizard.dead and fallen.has(String(wizard.name)):
			wizard.dead = true


## The windows each person is shown (see `windows`), by peer id: what a creature's feed is cut to.
## `by_peer` is peer id -> that person's wizard.
func views(arena: Arena, by_peer: Dictionary) -> Dictionary:
	var out := {}
	for peer: int in by_peer:
		out[peer] = windows(peer, by_peer[peer], arena)
	return out


## The windows a person is shown: their screen's (their own wizard's, or the one a fallen person is
## given) and, while their Scrying Eye is on someone, that wizard's. Each with its margin.
func windows(peer: int, own: Wizard, arena: Arena) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var focus := focus_of(peer, own, arena)
	if focus != null:
		out.append(view_of(arena, focus))
	var scried := arena.get_node_or_null(NodePath(String(scry.get(peer, "")))) as Wizard
	if scried != null:
		out.append(view_of(arena, scried))
	return out


## The people who are told of a spell cast at `origin`. A spell only its caster sees (a Hex) goes to
## the caster alone. A spell that stays goes to everyone here, since it may be walked into long
## after it was cast and the server's copy hurts whoever it touches. A passing one (a shot) goes to
## the people whose window, grown by how far it carries, takes in where it was cast: nobody else
## can be reached by it. Decided once, when it is cast: a cast that came and went with a person's
## view would start over each time it came back (see CastNode).
func audience(arena: Arena, spell: Spell, origin: Vector2, caster_peer: int, here: Array,
	by_peer: Dictionary) -> Array:
	if spell != null and spell.secret:
		return [caster_peer] if here.has(caster_peer) else []
	if spell == null or not passes(spell):
		return here
	var out := []
	for peer: int in here:
		for window: Rect2 in windows(peer, by_peer.get(peer), arena):
			if window.grow(carries(spell)).has_point(origin):
				out.append(peer)
				break
	return out


## True for a spell that only passes through the world: a single shot, which is gone once it has
## flown its reach. Everything else (a wall, a cloud, a field, a creature, anything a spell leaves
## standing) may be walked into long after it was cast, and its data does not say how long it stays,
## so it is told to everyone.
static func passes(spell: Spell) -> bool:
	return String(spell.strikes.get("by", "")) == "shot" and spell.lasts <= 0.0


## How far a passing spell carries from where it is cast, from its own data: the farthest of its
## reaches (a shot's, a ray's), and how far it strikes.
static func carries(spell: Spell) -> float:
	var far := float(spell.strikes.get("reach", 0.0))
	for part: Dictionary in spell.parts:
		far = maxf(far, float(part.get("reach", 0.0)))
	return maxf(far, float(spell.strike_reach) * float(ArenaGen.TILE))
