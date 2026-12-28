class_name StatusBubbles
extends RefCounted

## The little bubbles that ring a wizard, one for each state it is in (frozen, wet, burning,
## hexed...), so everyone can see what is the matter with them. They go round
## the wizard clockwise from the top, in the order the states began. A state that wears off by the
## clock has a ring round its bubble that empties like a clock winding
## down. Holding the breath is one of them, and when its ring is empty it turns into choking.
## Reached as `wizard.bubbles`.
## A copy of a wizard on another machine shows what the driving machine sends (`shown_states`):
## every state but a curse, which only its caster and the hexed one see.

const ICONS := preload("res://art/fx/status_icons.png")
const ORDER := ["frozen", "slowed", "tangled", "mired", "dazed", "hexed", "silenced",
	"holding", "choking", "confused",
	"fleeing", "bleeding", "veiled", "hasted", "adrenaline", "unlimited", "extra_jump",
	"featherlight", "wet",
	"burning", "oiled", "sturdy", "fireproof", "invisible", "unconscious", "pursued", "mending",
	"second_chance", "doll"]
const ICON := 9.0         # a picture is 9 pixels
const RADIUS := 5.5       # the bubble
const RING_COLOR := Color(0.92, 0.95, 1.0, 0.95)
# the distance along the ring from one bubble to the next: they nearly touch
const SPACING := 11.5
const PER_ROUND := 21     # bubbles in the first round about the wizard; the next round is wider
const ROUND_STEP := 11.0
const WIZARD_RX := 32.0   # the ring lies outside the body, so no bubble covers any of the wizard
const WIZARD_RY := 46.0
const NAMES := {"frozen": "Frozen", "slowed": "Slowed", "tangled": "Tangled", "dazed": "Dazed",
	"hexed": "Hexed", "mired": "Trudging", "featherlight": "Light as a feather",
	"silenced": "Silenced", "holding": "Holding breath", "choking": "Choking", "confused": "Confused",
	"fleeing": "Fleeing", "bleeding": "Bleeding", "veiled": "Veiled", "hasted": "Hasted",
	"adrenaline": "Adrenaline", "unlimited": "Unlimited stamina", "extra_jump": "Extra jump",
	"wet": "Wet", "burning": "Burning", "oiled": "Oiled", "sturdy": "Sturdy", "fireproof": "Fireproof",
	"invisible": "Invisible", "unconscious": "Unconscious", "pursued": "Pursued", "mending": "Mending",
	"second_chance": "Second chance", "doll": "Voodoo"}
const TIPS := {
	"wet": "Take more damage from electricity\nFreeze faster and for longer",
	"burning": "Take fire damage over time\nSet fire to anything else you touch",
	"oiled": "Burn for longer",
	"sturdy": "Take less damage\nMove slower",
	"fireproof": "Immune to fire and lava",
	"invisible": "Invisible to others",
	"unconscious": "Cannot move or act",
	"pursued": "Chased by an invincible snail\nIt kills at a touch",
	"frozen": "Cannot move, act, or breathe",
	"slowed": "Move slower",
	"tangled": "Move slower\nCannot jump",
	"mired": "Move slower\nCannot jump",
	"featherlight": "Fall slowly",
	"dazed": "Move slower\nCannot cast spells or chant incantations",
	"hexed": "Take more damage\nCannot hide from whoever cast it",
	"silenced": "Cannot cast spells or chant incantations",
	"holding": "Cannot inhale, exhale, or speak\nTurns into choking when your air runs out",
	"choking": "Out of air\nTake damage over time",
	"confused": "Cast random spells",
	"fleeing": "Cannot move toward whoever cast it",
	"bleeding": "Take damage over time\nMove slower and casting is shakier",
	"veiled": "Negates the next few attacks",
	"hasted": "Run faster",
	"adrenaline": "Run faster\nTake less damage\nDeal more damage",
	"unlimited": "Spells cost no stamina",
	"extra_jump": "Jump again in mid-air",
	"mending": "Regain max stamina over time",
	"second_chance": "Come back to life if you die\nOnly works once",
	"doll": "Take a punch whenever the doll is punched",
# what each state does to whoever is in it, as the spellbook says when the mouse rests on its
# picture
}
const MIDDLE := Vector2(0.0, -34.0)

# the first round's ellipse round a bear and a golem, as its box from the feet. A wizard's ring is
# too small for them: theirs pass outside all they are drawn as while they live, but the claws'
# slash, by a bubble's width (held to the art by a test, tests/form_pictures.gd)
const RINGS := {
	"bear": Rect2(-74.911, -122.11, 149.821, 142.22),
	"golem": Rect2(-91.776, -129.474, 183.553, 148.948),
}

static var _places := {}  # [form, k] -> place_of(k): the ring is walked once for each

var wizard: Wizard
var _active: Array[String] = []   # in the order they began
var _left := {}                   # name -> seconds left now, or -1 when there is no clock to it
var _most := {}                   # name -> the most seconds seen left, the whole of the ring
var _layer: BubbleLayer


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## Looks at what the wizard is in, notes what began and what ended, and asks for a redraw while
## there is anything to show.
func tick() -> void:
	var now := _states(true)
	var had := not _active.is_empty()
	for name: String in _active.duplicate():
		if not now.has(name):
			_active.erase(name)
			_most.erase(name)
	for name: String in ORDER:
		if now.has(name) and not _active.has(name):
			_active.append(name)
		if now.has(name):
			var seconds: float = now[name]
			if seconds > 1.0e8:
				seconds = -1.0
			_left[name] = seconds
			if seconds > 0.0:
				_most[name] = maxf(_most.get(name, 0.0), seconds)
	if had or not _active.is_empty():  # (once more after the last one ends, so the layer is cleared)
		_layer.queue_redraw()


## Every state the wizard is in now, with the seconds it has left (-1 when it is not on a clock).
## This is the true state, for the match
## recorder: the hexed are logged for everyone, though the bubble shows the curse only to the caster
## and the hexed one (see _states).
func states() -> Dictionary:
	return _states(false)


## drawn: what the person at this machine is shown. A curse is drawn only for its caster and the
## hexed one, so nobody else sees it.
## What the person at this machine is shown: the states, with a curse only for its caster and the
## hexed one (the same list the bubbles are drawn from).
func drawn() -> Dictionary:
	return _states(true)


func _states(drawn: bool) -> Dictionary:
	var states := {}
	if wizard.dead:
		return states
	if wizard.is_likeness():
		if WizardNet.is_mine(wizard):
			return wizard.told_states.duplicate()  # (the server decides all of them: see Net)
		return wizard.shown_states.duplicate()
	var tree := wizard.get_tree()
	if wizard.is_frozen():
		states["frozen"] = WizardBody.frozen_left(wizard)
	if WizardStatus.is_slowed(wizard):
		states["slowed"] = wizard.slow_time if wizard.slow_time > 0.0 else -1.0
	if wizard.tangle_time > 0.0:
		states["tangled"] = wizard.tangle_time
	var viewer := tree.get_first_node_in_group("player")  # the person at this machine
	var hex := Hex.on(tree, wizard) if not drawn or wizard == viewer else Hex.on_for(tree, wizard,
		viewer)
	if hex != null:
		states["hexed"] = hex.left()
	if Silence.covers(tree, wizard):
		states["silenced"] = -1.0
	if wizard.lungs.holding() and not wizard.is_frozen():
		# seconds of breath left
		var air := wizard.deep_breath_time if wizard.deep_breath_time > 0.0 else wizard.lungs.air
		if wizard.golem.on:
			air = wizard.golem.time_left()  # the stone holds its breath for as long as it lasts
		if air > 0.0:
			states["holding"] = air
		else:
			states["choking"] = -1.0
	if wizard.sink_time > 0.0:
		states["mired"] = wizard.sink_time
	if wizard.feather_time > 0.0:
		states["featherlight"] = wizard.feather_time
	if wizard.daze_time > 0.0:
		states["dazed"] = wizard.daze_time
	if wizard.rage_time > 0.0:
		states["confused"] = wizard.rage_time
	if wizard.fear_time > 0.0:
		states["fleeing"] = wizard.fear_time
	var bleed := Hemorrhage.on(tree, wizard)
	if bleed != null:
		states["bleeding"] = bleed.left()
	if wizard.veil > 0:
		states["veiled"] = -1.0
	if wizard.haste_time > 0.0:
		states["hasted"] = wizard.haste_time
	if wizard.adrenaline_time > 0.0:
		states["adrenaline"] = wizard.adrenaline_time
	# (the waiting room's endless stamina shows too, with no clock to it: see `_left`)
	if wizard.infinite_time > 0.0:
		states["unlimited"] = wizard.infinite_time
	if wizard.air_jump_time > 0.0:
		states["extra_jump"] = wizard.air_jump_time
	if wizard.wet_time > 0.0:
		states["wet"] = wizard.wet_time
	if wizard.burning_time > 0.0:
		states["burning"] = wizard.burning_time
	if wizard.oiled_time > 0.0:
		states["oiled"] = wizard.oiled_time
	if (wizard.golem.on and wizard.golem.shown) or wizard.obsidian_time > 0.0:
		states["sturdy"] = wizard.golem.time_left() if wizard.golem.on else wizard.obsidian_time
	if wizard.obsidian_time > 0.0:
		states["fireproof"] = wizard.obsidian_time
	if wizard.fade_time > 0.0:
		states["invisible"] = wizard.fade_time
	if wizard.fainted:
		states["unconscious"] = -1.0
	if wizard.mending.flowing():
		states["mending"] = wizard.mending.left()
	if wizard.mending.is_armed():
		states["second_chance"] = -1.0
	if not VoodooDoll.of(tree, wizard).is_empty():
		states["doll"] = -1.0
	for snail: InvincibleSnail in tree.get_nodes_in_group("snails"):
		if snail.target == wizard:
			states["pursued"] = -1.0
	return states


## How full the clock ring of a state is: 1 just begun, 0 run out. -1 for a state with no clock.
func ring_of(name: String) -> float:
	var seconds: float = _left.get(name, -1.0)
	if seconds < 0.0:
		return -1.0
	return clampf(seconds / maxf(_most.get(name, seconds), 0.001), 0.0, 1.0)


func names() -> Array[String]:
	return _active


## The node the bubbles are drawn on: a child of the wizard, in front of its body.
func layer() -> Node2D:
	_layer = BubbleLayer.new()
	_layer.bubbles = self
	_layer.z_index = 5
	_layer.visibility_layer = 4  # its own layer, which the waiting room's mirror leaves out
	return _layer


## Where the bubble that is the k-th to have begun sits: places go clockwise from the top, each the
## same short way along the ring from the last, and a second round lies
## outside the first. A bubble always takes the next place, so where to look never changes with how
## many there are.
func place_of(k: int) -> Vector2:
	# (the body that is drawn now: a golem is not seen until the stone has risen)
	var form := ""
	if wizard != null:  # (where the places of a wizard's own ring are asked about by themselves)
		form = "bear" if wizard.bear.on else ("golem" if wizard.golem.shown else "")
	var key := [form, k]
	if _places.has(key):
		return _places[key]
	var ring := ring_round(form)
	var round_index := k / PER_ROUND
	var rx := ring.size.x * 0.5 + round_index * ROUND_STEP
	var ry := ring.size.y * 0.5 + round_index * ROUND_STEP
	var want := SPACING * (float(k % PER_ROUND) + 0.5 * round_index)
	var angle := 0.0
	var walked := 0.0
	var last := Vector2(0.0, -ry)
	while walked < want and angle < TAU:
		angle += 0.01
		var here := Vector2(sin(angle) * rx, -cos(angle) * ry)  # from the top, going clockwise
		walked += here.distance_to(last)
		last = here
	_places[key] = ring.get_center() + last
	return _places[key]


## The box of the first round's ellipse, from the feet: a wizard's, or a form's (see RINGS).
static func ring_round(form: String) -> Rect2:
	if form == "":
		return Rect2(MIDDLE - Vector2(WIZARD_RX, WIZARD_RY), Vector2(WIZARD_RX, WIZARD_RY) * 2.0)
	return RINGS[form]


## The name of the state whose bubble is under a point on the layer, or "".
func name_at(point: Vector2) -> String:
	for k in _active.size():
		if place_of(k).distance_to(point) <= RADIUS + 2.0:
			return _active[k]
	return ""


## Draws the bubbles on the layer, and the name of the one the mouse is over.
func draw(canvas: CanvasItem) -> void:
	if _active.is_empty() or wizard.dead:
		return
	for k in _active.size():
		_draw_one(canvas, _active[k], place_of(k))
	var hovered := name_at(_layer.get_local_mouse_position())
	if hovered != "":
		var font: Font = Lettering.PIXEL
		var fsize := 11
		var name_text: String = NAMES[hovered]
		var seconds: float = _left.get(hovered, -1.0)
		var time_text := " %ds" % ceili(seconds) if seconds > 0.0 else ""
		var idx := _active.find(hovered)
		var anchor := place_of(idx) if idx >= 0 else _layer.get_local_mouse_position()
		var name_w := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var total_w := name_w + (font.get_string_size(time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			if time_text != "" else 0.0)
		# Minimal outlined floating text anchored quietly above the hovered bubble (no box).
		var at := anchor + Vector2(-total_w * 0.5, -RADIUS - 5.0)
		var ink := Color(0.06, 0.03, 0.08, 0.95)
		canvas.draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 3, ink)
		canvas.draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color("#fff2c8"))
		if time_text != "":
			var tx := at + Vector2(name_w, 0.0)
			canvas.draw_string_outline(font, tx, time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 3, ink)
			canvas.draw_string(font, tx, time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color("#d4c4a8"))


func _draw_one(canvas: CanvasItem, name: String, at: Vector2) -> void:
	canvas.draw_circle(at, RADIUS, Color(0.06, 0.05, 0.1, 0.8))
	var index := ORDER.find(name)
	canvas.draw_texture_rect_region(ICONS, Rect2(at - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)),
		Rect2(index * ICON, 0.0, ICON, ICON))
	var ring := ring_of(name)
	if ring >= 0.0:
		# what is left of the time, from the top, clockwise
		canvas.draw_arc(at, RADIUS + 0.5, -PI * 0.5, -PI * 0.5 + TAU * ring, 24, RING_COLOR, 1.0)
	else:
		canvas.draw_arc(at, RADIUS + 0.5, 0.0, TAU, 24, Color(RING_COLOR, 0.3), 1.0)
	# how many blows it will still turn away, in the corner of its bubble
	if name == "veiled" and wizard.veil > 0:
		var font := ThemeDB.fallback_font
		var corner := at + Vector2(3.0, 9.0)
		canvas.draw_string_outline(font, corner, str(wizard.veil), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3,
			Color(0.05, 0.04, 0.09))
		canvas.draw_string(font, corner, str(wizard.veil), HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
			Color(1.0, 1.0, 1.0))


## The layer itself: it does nothing but ask the bubbles to draw on it.
class BubbleLayer extends Node2D:
	var bubbles: StatusBubbles

	func _draw() -> void:
		bubbles.draw(self)
