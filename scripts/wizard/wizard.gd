class_name Wizard
extends CharacterBody2D

## A wizard: the body every wizard in the game has, the player's and every other wizard's in a
## match. It is driven either by a person (the keyboard
## and the mouse) or by a WizardBrain, and from there it is the same body: the same walk, jump,
## stamina, wounds, shoves and status
## effects, so a spell does the same to any of them. Its origin is at its feet, so it stands exactly
## on whatever is under it.
## Each is made of parts (see PartsLook): the look is the whole choice, written as one String.

signal damaged(amount: int)
signal died
# a fallen person clicked to watch the next wizard (the record of the tick says so)
signal watch_asked
signal cast_broken(applied: int)  # the server dropped this person's stroke (see _show_interrupt)

const SPEED := 300.0
const JUMP_VELOCITY := -520.0
const JUMP_COST := 5.0  # stamina a jump takes; with less than this, you can't jump
const RUN_COST := 0.12   # stamina per second of walking or running on the ground
# what you start with, and the most you can ever have: a hit lowers the most you have, and healing
# raises it again, but not past this
const MAX_STAMINA := 200.0
const STAMINA_REGEN := 20.0   # per second
# seconds after a spell (or a faint, or a blow) before regen starts; walking and jumping do not make
# it wait
const REGEN_DELAY := 1.0
const ADRENALINE_TAKEN := 0.6   # how much of a blow gets through under Adrenaline
const ADRENALINE_DEALT := 1.5   # and how much harder the wizard's own blows land
# how fast a shove dies away on the ground, in pixels a second each second
const SHOVE_SHED := 1500.0
# how slowly a blow's sideways speed dies away in the air, in pixels a second each second
const AIR_DRAG := 100.0
# how much of a walking pace the keys can give or take away in the air once a wizard has been thrown
# or pulled
const AIR_STEER := 0.5
# how fast the keys can add to or turn a wizard's sideways speed then, in pixels a second each
# second
const AIR_ACCEL := 300.0
# and how fast they can when the wizard jumped or walked off a ledge themselves: they steer as
# freely as on the ground
const AIR_OWN_ACCEL := 2400.0
## The sound of a footstep on each biome's ground (NOX SOUND's Footsteps Essentials,
## tools/make_nox_sounds.py).
const STEP_SOUNDS := {"graveyard": "step_dirt", "mountains": "step_snow", "jungle": "step_leaves",
	"ashlands": "step_gravel", "castle": "step_tile",
	"underground": "step_rock", "portals": "step_grass", "ocean": "step_wood"}
## How fast a wizard must be falling (px/s) to be heard landing.
const LAND_SPEED := 380.0
const OIL_GRIP := 90.0        # and on oil, which is more slippery still
# how fast a wizard on ice can change speed, in pixels a second each second
const ICE_GRIP := 150.0
const VEIL_BLOWS := 2           # how many blows a Crimson Veil turns away
const OBSIDIAN_SHOTS := 0.5     # and how much of a shot's damage gets through
const INTERRUPT_DAMAGE := 6     # a blow this big while a spell is being drawn breaks the spell
const GET_UP := 10.0            # a wizard who has fainted stands up with this much stamina
# seconds a Faint keeps someone down: it costs the caster maximum stamina, so it has to be worth it
const FAINT_TIME := 4.0
const BODY_HEIGHT := 78.0     # from the feet to the top of the hood
const SHAPE_RADIUS := 12.0    # the body that things hit, as wizard.tscn has it
const SHAPE_HEIGHT := 74.0
const COYOTE_TIME := 0.1      # a jump still works this long after walking off a ledge
const JUMP_BUFFER := 0.12     # a jump pressed this long before landing happens on landing
const HURT_GRACE := 0.5       # after a hit, further hits are ignored this long
const STEP_EVERY := 0.32      # seconds between footstep sounds while running
## The bear's animations, whose frames are cut to these names.
const ANIMATIONS := {
	"idle": {"fps": 8.0}, "run": {"fps": 12.0}, "jump": {"fps": 10.0, "loop": false},
		"fall": {"fps": 8.0},
	"cast": {"fps": 8.0},                      # the hand held up while a stroke is drawn
	"release": {"fps": 16.0, "loop": false},  # thrust forward as the spell goes off
	"hit": {"fps": 12.0, "loop": false}, "death": {"fps": 9.0, "loop": false},
}
const SPAWN_TIME := 0.7       # a wizard summoned into the world arrives out of a circle this long
# a wizard below this has fallen off the map (in a world, the bottom of it)
const FALL_LIMIT := 800.0

# Swimming (the ocean, chapter 20): out of its depth in a sea a wizard sinks slowly, each tap of
# jump is a stroke that lifts it, and S dives.
const SWIM_STROKE := 300.0   # the speed a stroke lifts the wizard at, in pixels a second
const SWIM_GRAVITY := 450.0  # how quickly it slows from that, and sinks again
const SINK_SPEED := 170.0    # the fastest it sinks by itself
const DIVE_SPEED := 300.0    # and the fastest it dives
const FALL_SHAKE_REACH := 500.0  # a wizard falling this near shakes a screen a little
# seconds between a brain's strokes: a person taps the key, they do not hold it (see
# WizardBrain._swim)
const STROKE_EVERY := 0.28
# Flying (the sky, chapter 19): no ground and no jump. A, D, W and S steer, and with no key down the
# wizard drifts slowly down.
const FLY_SPEED := 300.0     # sideways and up and down
const FLY_DRIFT := 30.0      # how fast the wizard drifts down when nothing is pressed
const FLY_ACCEL := 900.0     # how quickly the up and down speed follows the keys
# falling this fast and going nowhere, this long, a body is caught in rock
const WEDGED_SPEED := 700.0
const WEDGED_FOR := 0.6
# and one that goes nowhere at this speed, inside rock, is caught in it (one standing quietly is
# well where it is)
const STRUGGLES := 100.0
# --- What the other machines of a network game see of this wizard (see share and Net)
# -------------------------------------
## Only the machine that drives a wizard (its multiplayer authority) moves it and decides what
## happens to it. A MultiplayerSynchronizer
## copies these to the others, where the wizard is a likeness that follows them. Playing alone,
## every wizard is driven here.
const FROZEN := 1
const SHIELDED := 2
const OBSIDIAN := 4
const STUCK := 8
const GROUNDED := 16
const ROOTED := 32
const SLOWED := 64
const FADED := 128
const VEILED := 256
const WILD := 512
# the stone when the world has none to show (an AI tool, a lab)
const GOLEM_EARTH := preload("res://art/tiles/earth_cemetery.png")
const GOLEM := 8192
const WET := 1024
const BURNING := 2048
const OILED := 4096
const BREATHING := 16384  # a Breathe is mending them (see SelfMending's motes)
const MUDDY := 32768      # a Mud Mask is
const FADE_ALPHA := 0.35  # how much of a veiled wizard shows
const GLIDE := 0.45  # how much of the way to where it really is a likeness moves each physics frame
const SNAP := 160.0  # farther than this, and it is put there at once (a step, a portal, a rift)

## The debuffs that change how the body walks. Under the dedicated server the person's own wizard on
## their machine is a guess at the server's one, and it takes these from the world as the server's
## does (a thicket, a pond): else it walks free until the server's word arrives and is pulled back.
const WALKING_DEBUFFS := ["slow", "sink", "tangle", "root"]


# how fast a wave carries the wizard
static var surf: Dictionary = Motion.of("Tide Surf", "drive")
# the fastest a wizard falls under a Featherfall, in pixels a second
static var feather_fall: float = BodyStates.fall("featherlight")
var swim_time := 0.0         # above zero while the wizard is out of its depth in a sea (see swim)
# set by a world with no ground (the sky): the wizard steers freely instead of walking
var flying := false
# where a flying wizard's feet may be: it stops at the edge of it. Empty: anywhere
var fly_box := Rect2()
# the way the end of the sky pushed it back on its last move, as is_on_wall() says for a
# wall: +1 for the right or bottom end, -1 for the left or top, 0 for neither (see
# WizardMotion)
var edge_touch := Vector2.ZERO
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var look := PartsLook.DEFAULT_LOOK:  # which wizard this is: what it is made of (see PartsLook)
	set(value):
		if value == look:
			return
		look = value
		if is_node_ready():
			WizardShow.dress(self)

# what plays this wizard (a WizardBrain, or SkyBrain); none while a person does
var brain: RefCounted
# a brain's wizard draws its spells through this; a person's strokes are read by the arena's own
var caster: Caster
# the ways about the world, for a wizard that walks it by itself; none in the waiting room
var nav: WorldNav
var last_spell := ""
# what is asked of the body this tick, by a person's keys or by a brain: one record either way (see
# InputRecord)
var pad: Pad = Pad.new(self)
# where a chant is typed and said, by a person's keys or a brain's
var chant_box: ChantBox = ChantBox.new(self)
var keys: PersonInput = PersonInput.new(self)  # a person's keys and mouse, made into that record
# under --netserver, on this person's own machine: the records the server has not applied yet, which
# are replayed when a snapshot corrects the wizard (see WizardPredict)
var unacked: Array[InputRecord] = []
var vine: VineHold = VineHold.new(self)  # the vine (Liana) the wizard is hanging on, if any
var pen: Pen = Pen.new(self)  # the stroke a brain's wizard is drawing
var eyes: Eyes                      # the screen a person in this wizard's place would have
var stamina := MAX_STAMINA
# what stamina can reach for now. Hits and the Rift wear it down; you die when it is gone
var max_stamina := MAX_STAMINA
# the pages in the wizard's book: all of them in the waiting room, the ones found in a world
var ledger: Ledger = Ledger.complete()
# true while a replay runs the steps again: no sound or particles (see WizardStep)
var replaying := false
## While replaying: how many ticks before the present the tick being played is (a node of the world
## that moves is asked where it was then).
var replay_back := 0
var movement_enabled := true  # the arena turns this off while a typing box or the spellbook is open
var infinite_time: float: # Blessing of the Wellspring: stamina does not run out while this lasts
	get: return status.left(&"infinite")
	set(seconds): status.set_left(&"infinite", seconds)
var slow_time: float: # frost slows the caster while this lasts
	get: return status.left(&"slow")
	set(seconds): status.set_left(&"slow", seconds)
# water on the body: lightning strikes harder, and no fire takes hold (see Coating)
var wet_time: float:
	get: return status.left(&"wet")
	set(seconds): status.set_left(&"wet", seconds)
var burning_time: float: # alight: a burn bites each half second while this lasts
	get: return status.left(&"burning")
	set(seconds): status.set_left(&"burning", seconds)
var oiled_time: float: # oil on the body: a fire that takes hold burns twice as long
	get: return status.left(&"oiled")
	set(seconds): status.set_left(&"oiled", seconds)
# the ring of little pictures that shows what state it is in
var bubbles: StatusBubbles = StatusBubbles.new(self)
var coat: Coating = Coating.new(self)  # what clings to the body: water, flame, oil
var sink_time: float: # quicksand: slowed, and unable to jump while this lasts
	get: return status.left(&"sink")
	set(seconds): status.set_left(&"sink", seconds)
var tangle_time: float: # caught in thorns: nearly stopped, and unable to jump while this lasts
	get: return status.left(&"tangle")
	set(seconds): status.set_left(&"tangle", seconds)
# the Blessing of the Deep Breath: the breath is held while this lasts, under water or not
var deep_breath_time: float:
	get: return status.left(&"deep_breath")
	set(seconds): status.set_left(&"deep_breath", seconds)
var lungs: Lungs = Lungs.new(self)  # the air it holds, and the water around it
var haste_time: float: # the Chant of Swift Feet: faster on foot while this lasts
	get: return status.left(&"haste") if not ledger.is_settled("haste") else 1.0e9
	set(seconds): status.set_left(&"haste", seconds)
var air_jump_time: float: # the Blessing of Skystep: a jump in the air is allowed while this lasts
	get: return status.left(&"air_jump") if not ledger.is_settled("double_jump") else 1.0e9
	set(seconds): status.set_left(&"air_jump", seconds)
# Adrenaline: the wizard is hasted, takes less damage and deals more while this lasts
var adrenaline_time: float:
	get: return status.left(&"adrenaline")
	set(seconds): status.set_left(&"adrenaline", seconds)
# Obsidian Armor: shots do half, fire and lava do nothing, and the wizard is slower while this lasts
var obsidian_time: float:
	get: return status.left(&"obsidian")
	set(seconds): status.set_left(&"obsidian", seconds)
var surf_time: float: # Tide Surf: a wave carries the wizard along surf_dir while this lasts
	get: return status.left(&"surf")
	set(seconds): status.set_left(&"surf", seconds)
var fade_time: float: # Sneak: the wizard shows only faintly while this lasts
	get: return status.left(&"fade")
	set(seconds): status.set_left(&"fade", seconds)
# Rocket Jump: the flame lifts the wizard, slowly at first and then faster, while this lasts
var rocket_time: float:
	get: return status.left(&"rocket")
	set(seconds): status.set_left(&"rocket", seconds)
# the level the Rocket Jump in use was cast at: its drive is read at it (see WizardMotion.fall)
var rocket_level := 1
var feather_time: float: # Featherfall: the wizard falls as slowly as a feather while this lasts
	get: return status.left(&"feather")
	set(seconds): status.set_left(&"feather", seconds)
var surf_dir := 1.0
var veil := 0  # hits a Crimson Veil will still turn away
var fainted := false  # knocked out by a Faint: down on the ground for FAINT_TIME
# fainted by their own choice (a Long Rest): down until they have mended, or a blow wakes them
var asleep := false
# the heals over time, the second chance and the rest of what mends the wizard
var mending: Mending = Mending.new(self)
var safe_place: SafePlace = SafePlace.new(self)  # where it last stood safely
# the air jump is spent by one use, and comes back when the wizard lands
var air_jump_ready := false
# the push of the air along the ground, set every frame by the world that has wind (the snowy peaks)
var wind := 0.0
var daze_time: float: # a Thunderclap: slow, and no spell or chant, while above zero
	get: return status.left(&"daze")
	set(seconds): status.set_left(&"daze", seconds)
# Fight or Flight, fighting: the game casts for the wizard while above zero, and the wizard casts
# nothing of their own
var rage_time := 0.0
# Fight or Flight, fleeing: the wizard cannot move toward afraid_of while above zero
var fear_time := 0.0
var afraid_of: Wizard
var root_time: float: # no walking or jumping while above zero
	get: return status.left(&"root")
	set(seconds): status.set_left(&"root", seconds)
var dead := false
# a likeness the server has stopped telling this machine about (out of view, or hidden by a
# rule: see Interest): it is not drawn here
var out_of_sight := false
var facing := 1.0
# which way a wizard made of parts is drawn facing, when that is not the way it goes (a cast, the
# pen, a pull or a shove: see WizardPose); 0 is the way it faces. Ask WizardStance.turned
var look_dir := 0.0
var casting := false      # true while the caster has a stroke in progress (set by the arena)
# the spells this wizard has cast (each cast's luck is drawn from this count)
var casts_made := 0
# spell -> the nodes its last cast of it put into the world (some may be gone since)
var made := {}
# the portal of a collapsing world is carrying the wizard up: they cast and fight, but cannot walk
# or fall
var drawn := false
# which of a wizard made of parts' many animations to play
var pose: WizardPose = WizardPose.new(self)
var punch: Punch = Punch.new(self)  # a blow with the weapon, for no stamina (P)
# the bear shape (Wild Shape), when the wizard has taken it
var bear: WildShape = WildShape.new(self)
# the body of stone (Golem), when the wizard has taken it
var golem: GolemForm = GolemForm.new(self)
# the school being drawn (set by the arena); the trail and the sparks take it
var cast_color := Color.WHITE
# `casting` and `cast_color` as the driving machine has them. A person's own hand is ahead of the
# server that drives their wizard, so these are not sent onto the two themselves: a likeness takes
# them (see WizardNet.follow), and a person's own wizard takes a new color while it draws nothing
# (a cast the server makes for them, a chant's)
var net_casting := false
var net_cast_color := Color.WHITE:
	set(color):
		if color != net_cast_color and not (casting and WizardNet.is_mine(self)):
			cast_color = color
		net_cast_color = color
# the machine that drives this wizard, as a peer id; 0 for this machine. Set before the wizard
# enters the tree
var peer := 0
# a person plays this wizard, here or on another machine; false for one a brain plays (on the host)
var human := true
# where the driving machine has the wizard; a likeness glides there
var net_position := Vector2.ZERO
# the server's newest word on this person's own wizard ({"own", "ack"}), made in its next physics
# tick (see WizardPredict.step); {} when there is none
var correction := {}
# the status bubbles the server says this person's wizard has (name -> seconds left); {} when it
# says none (see StatusBubbles)
var told_states := {}
var predicted := {}
# how fast and which way it is going there, for a likeness's animation. Sent in place of `velocity`
# and `facing` themselves: on a person's own machine under the dedicated server those are predicted,
# and a synchronizer writing them every frame undid the prediction (the jitter of 2026-12-11)
var net_velocity := Vector2.ZERO
var net_facing := 1.0
var shown_anim := &"idle"  # the animation the driving machine plays
# the chant being typed so far, shown over the head for others to read (as a stroke is for others to
# read); empty when none
var shown_words := ""
# the stroke being drawn, in the world, for others to see and read
var shown_stroke := PackedVector2Array()
# FROZEN, SHIELDED, OBSIDIAN, STUCK, GROUNDED, ROOTED and SLOWED, as the driving machine has them
var marks := 0
# the status bubbles the driving machine sends the others: every state it is in, name -> seconds
# left (-1 for a state with no clock). Hexed is never sent (see WizardNet.shown_states_of)
var shown_states := {}
var feather_motes := 0.0
# the caster has read this tick's record already (a brain's, before it thinks)
var hand_read := false
# Minds took this tick's thinking for it already (see Minds), so the body's own turn goes
# straight to its step
var minded := false
# the physics ticks this wizard has been asked for something in: the tick number of its records
var input_tick := 0
var jump_strength := 1.0  # how much of a full jump was asked for
var overlay: Node2D  # draws the ice, and the stroke a brain's wizard is drawing, over the sprite
var feathers: CPUParticles2D  # the pale feathers that drift about a wizard under Featherfall
# a moment after one is turned away, in which a burn or a second blow is turned away with it
var veil_cool := 0.0
var faint_left := 0.0
var slide := 0.0  # the sideways speed carried over on ice
var shove := Vector2.ZERO  # a Push on the caster: slides them for a moment, then fades
# thrown or pulled through the air by something else: the keys can only nudge that, where in a jump
# of their own choosing they steer freely
var launched := false
# where the last step left the wizard: if it is anywhere else, something moved it
var placed_at := Vector2.ZERO
# the sideways speed carried through the air from a jump: the keys only nudge it
var air_vx := 0.0
var stuck_time := 0.0         # how long a giant's stomp has the player stuck in the ground
var sunk := false             # it is drawn sunk in the ground (see WizardSunk)
var body_material: ShaderMaterial  # cuts the body off at the waist while stuck
var status: StatusEffects = StatusEffects.new()  # the timed conditions above, each a Timer
var shield_time: float:
	get: return status.left(&"shield")
	set(seconds): status.set_left(&"shield", seconds)
var frozen_time: float: # frozen in ice: held fast, and shattered out of it by Air or Earth
	get: return status.left(&"frozen")
	set(seconds): status.set_left(&"frozen", seconds)
var since_spend := 0.0
# the wizard is moving their body along the ground (the last frame): the stamina does not come back
# meanwhile
var stepping := false
var flash := 0.0        # red flash after being hit
var grace := 0          # ticks left of the safety after a hit
# time left of the safety after a second chance, in which no blow lands, whatever struck it
var untouchable := 0.0
# hit source (instance id) -> ticks left before that source can hit this wizard again (see
# take_damage)
var source_grace := {}
var coyote := 0.0
var jump_buffer := 0.0
var step := 0.0
var dice_rng: RandomNumberGenerator  # see WizardNet.dice(self)
var dice_of := -1
var wedged := 0.0
var was_last := Vector2.ZERO
var rock_look := 0.0
var rock_about := false
var shrinking := ""       # the form whose body is still to be taken back (FormBody.shrink_later)
var firm := Vector2.INF   # where it last stood firmly
var firm_for := 0.0
var art := ""  # the folder of frames it wears now, if it is a bear or a golem
var ride_height := 0.0
# a wizard made of parts has its gem, its glow and its spell effects on a layer of their own, in the
# color of the spell (see magic_ramp.gdshader)
var magic: MagicLayer
# the color of the last spell it drew, which the gem shows; a wizard that has cast none shows a
# school of its own
var gem := Color.WHITE

var layer_alive := 0
var releasing := 0.0     # time left of the thrust that plays when a spell goes off
var hurt_anim := 0.0     # time left of the flinch after a hit
var barrier: BarrierBubble  # the Barrier as it is seen round the wizard
# while above zero, wooden platforms and stairs let the wizard through
var drop_time := 0.0

# out of play and drawn on no machine, as the one that drives it says: one who fell and watches, or
# the wizard of a server nobody plays at
var gone := false:
	set(value):
		if gone != value:
			gone = value
			WizardShow.show_or_hide(self)
# inside a Flytrap's mouth: not drawn till it lets go (every machine has the plant)
var swallowed := false:
	set(value):
		swallowed = value
		WizardShow.show_or_hide(self)
var faded_out := false  # not drawn: faded from sight, and not the wizard at this machine
var passed := false  # its fall has been shown
@onready var sprite: PartsSprite = $Look
func _ready() -> void:
	eyes = Eyes.new(self)
	add_child(status)
	add_child(bubbles.layer())
	add_child(CastingGlow.new(self))
	feathers = Featherfall.drift()
	add_child(feathers)
	status.ended.connect(func(which: StringName) -> void:
		if which == &"frozen" and not replaying:
			Shatter.spawn(get_parent(), center(), Color("#cdeeff")))  # the ice gives way
	# a 45 degree slope, the steepest a tunnel climbs, still counts as floor
	floor_max_angle = deg_to_rad(50.0)
	add_to_group("wizards")
	WizardShow.make_magic(self)
	WizardShow.dress(self)
	net_position = global_position
	if WizardNet.is_person(self):
		add_to_group("player")  # the one wizard the camera, the book and the bar belong to
	else:
		$Camera2D.queue_free()
		sprite.animation_finished.connect(_on_animation_finished)
		# it arrives through a summoning circle
		Fx.pop(get_parent(), global_position + Vector2(0, -2), "magic_02", Color("#d8d0e8"), 70.0,
			SPAWN_TIME + 0.2, 1.2, 1.5)
		Sfx.cue("wizard", "summon", global_position)
		if WizardShow.uses_parts(self):
			pose.arrive()
	if brain != null:
		WizardHand.make_caster(self)
	overlay = Node2D.new()
	overlay.z_index = 10
	overlay.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	overlay.draw.connect(WizardShow.draw_overlay.bind(self))
	add_child(overlay)
	body_material = ShaderMaterial.new()
	body_material.shader = load("res://scripts/fx/wizard_body.gdshader")
	sprite.shade(body_material)
	WizardShow.paint_stone(self)
	barrier = BarrierBubble.new(WizardShow.center_offset())
	add_child(barrier)


## The middle of the wizard's body in the world. Spells and enemies aim here, not at the feet.
func center() -> Vector2:
	return global_position + WizardShow.center_offset(self)


## Encases the wizard in ice: it cannot move for the same time an enemy stays frozen. The ice holds
## the body by itself (WizardStatus.is_held_fast), so whoever is broken out of it is free at once.
func freeze(seconds: float) -> bool:
	if not SpellTargets.decides():
		return true  # (a puppet's spell: the server does this to the body)
	frozen_time = maxf(frozen_time, seconds)
	return true


func is_wet() -> bool:
	return marks & WET != 0 if is_likeness() else wet_time > 0.0


func is_burning() -> bool:
	return marks & BURNING != 0 if is_likeness() else burning_time > 0.0


func is_oiled() -> bool:
	return marks & OILED != 0 if is_likeness() else oiled_time > 0.0


func is_frozen() -> bool:
	return marks & FROZEN != 0 if is_likeness() else frozen_time > 0.0


func thaw() -> void:
	frozen_time = 0.0


## Mends the wizard: the most stamina they can have rises by this much, and so does the stamina they
## have (never past the greatest a wizard can have). Only the driving machine mends a wizard, but
## for a heal over time, which a person's own machine `predicted`s (see `Mending`).
func heal(amount: float, predicted := false) -> void:
	if (is_likeness() and not predicted) or dead:
		return
	if bear.on:
		bear.mend(roundi(amount))  # a bear is not mended: the wizard under it is
		return
	var before := max_stamina
	max_stamina = minf(max_stamina + amount, MAX_STAMINA)
	stamina = minf(stamina + amount, max_stamina)
	# (what is predicted is not written down: a replay would write it again)
	if max_stamina > before and amount >= 1.0 and not is_likeness():
		MatchRecorder.event(self, "heal",
			{"id": get_instance_id(), "amount": snappedf(max_stamina - before, 0.1)})


## Back on their feet with all their stamina, as if they had not fallen: a place where nothing can
## end the visit calls this.
func revive() -> void:
	if not dead or is_likeness():
		return
	dead = false
	passed = false
	if layer_alive != 0:
		# (after the fall's own change, which waits its turn too: else a brain's wizard comes back as one
		# nothing can touch)
		set_deferred("collision_layer", layer_alive)
	max_stamina = MAX_STAMINA
	stamina = MAX_STAMINA
	movement_enabled = true
	modulate.a = 1.0


## True while a hit from this source (or, with none, from anything without one) would be turned
## away.
func _safe_from(source: Object) -> bool:
	if source == null:
		return grace > 0
	return source_grace.get(source.get_instance_id(), 0) > 0


## The safety that follows a hit: this source's own, or the general one when the hit names none.
## Counted in whole ticks: a spell that strikes again after just this long must land, and seconds
## worn down a tick at a time leave a sliver over that refused the blow. (The step is the one the
## game runs at now: a hurried clock takes fewer ticks over the same half second.)
func _begin_grace(source: Object) -> void:
	var ticks := roundi(HURT_GRACE / get_physics_process_delta_time())
	if source == null:
		grace = ticks
	else:
		source_grace[source.get_instance_id()] = ticks


## A hit lowers your most stamina and then gives a short grace, in which no other hit lands. A burn
## (grace_hit false) takes
## it without starting that grace, so a burn and a blow can both land.
## A hit that names its `source` (whatever struck: one spell's cast, see SpellTargets.hit_source_of)
## has a safety of its own: that source cannot hit this wizard again for
## HURT_GRACE, but a different source can land at once, and the safety that follows a hit with no
## source does not stop it. A hit with no source works as it always did.
func take_damage(amount: int, grace_hit := true, projectile := false, source: Object = null,
	by: Node = null) -> void:
	if is_likeness():
		# the machine that drives this wizard decides what a hit does, shows it here (see _show_hurt) and
		# tells whoever struck what it took (see MatchStats.hit)
		return
	if untouchable > 0.0 or (projectile and shield_time > 0.0) or dead or (grace_hit
		and _safe_from(source)) or amount <= 0:
		return
	if veil > 0 or veil_cool > 0.0:
		if veil_cool <= 0.0:
			veil -= 1
			veil_cool = 0.5
			Fx.burst(get_parent(), center(), SpellData.SCHOOL_COLORS["Blood"], 14, 140.0, 0.4, true)
			Sfx.cue("Crimson Veil", "glass", center(), -4.0)
			FloatText.spawn(get_parent(), center() + Vector2(0, -44), "Negated", Color("#ff6b7a"), 1.0)
		if grace_hit:
			_begin_grace(source)
		return
	if projectile and obsidian_time > 0.0:
		amount = maxi(1, roundi(amount * OBSIDIAN_SHOTS))  # black glass takes half of what a shot would
	if adrenaline_time > 0.0:
		amount = maxi(1, roundi(amount * ADRENALINE_TAKEN))  # a racing heart feels less
	if golem.on:
		amount = maxi(1, roundi(amount * GolemForm.taken))  # stone takes half of every blow
	# a hexed wizard takes half again as much, from the one who cast the hex
	amount = roundi(amount * Hex.multiplier(get_tree(), self, by))
	if grace_hit:
		_begin_grace(source)
	_suffer(amount)


## A wager lost: this much of the most stamina goes, whatever stands between (no veil, no grace, no
## armor), and it shows as any hurt does. It can kill.
func lose_wager(amount: int) -> void:
	if is_likeness() or dead or amount <= 0:
		return
	_suffer(amount, false)


## The loss of a hurt that has got through, and everything that shows it. (A wager lost shows as a
## hurt does, and is no blow.)
func _suffer(amount: int, blow := true) -> void:
	var had := maxf(max_stamina, 0.0)
	WizardBody.take_off(self, amount, blow)
	mending.struck()
	flash = 0.3
	hurt_anim = 0.25
	Sfx.speak(self, WizardLook.hurt_sound(look), center())
	_shake_own_screen(0.35 + amount * 0.02)
	FloatText.spawn(get_parent(), center() + Vector2(0, -24), "-%d" % amount, Color("#ff5a5a"), 1.1)
	Net.send(self, &"_show_hurt", [amount])
	damaged.emit(amount)
	if amount >= INTERRUPT_DAMAGE:
		_interrupt_cast()  # a blow this hard breaks a spell being drawn, whoever draws it
	if brain != null:
		brain.on_hurt(amount)
	var lost := minf(float(amount), had)  # (only what there was to lose)
	MatchStats.of(self).took(self, lost)
	WizardBody.check_death(self)
	MatchStats.of(self).hit(self, lost)


## A fallen wizard fades after its death tumble, and one a brain plays is gone. A likeness only
## fades: it stays until its scene does,
## as the machine that drives it may still be telling it things. So does a person's on the dedicated
## server: what they are shown of the match, and their asking to watch the next wizard, go through
## it.
func _on_animation_finished() -> void:
	# a person's own machine hides their wizard
	if dead and sprite.animation == &"death" and not (human and is_likeness()):
		var fade := create_tween()
		fade.tween_interval(0.4)
		fade.tween_property(self, "modulate:a", 0.0, 0.4)
		if brain != null and not is_likeness():
			fade.tween_callback(queue_free)


## Standing in water or lava.
func soak(surface_y: float, lava: bool) -> void:
	lungs.soak(surface_y, lava)
	if not lava:
		coat.soak()  # a body that has been in water is wet


func apply_debuff(kind: String, seconds: float) -> void:
	var guessing := is_likeness() and WizardNet.is_mine(self) and kind in WALKING_DEBUFFS
	if dead or (is_likeness() and not guessing):
		return
	match kind:
		"root":
			root_time = maxf(root_time, seconds)
		"slow":
			slow_time = maxf(slow_time, seconds)
		"daze":
			daze_time = maxf(daze_time, seconds)
			slow_time = maxf(slow_time, seconds)
			FloatText.spawn(get_parent(), center() + Vector2(0, -44), "Dazed", Color(0.85, 0.9, 1.0), 1.0)
		"sink":
			sink_time = maxf(sink_time, seconds)
		"tangle":
			tangle_time = maxf(tangle_time, seconds)


## True while the wizard stands in a ring of Silence, or is dazed by thunder: they can cast nothing.
func silenced() -> bool:
	return daze_time > 0.0 or bear.on or golem.on or Silence.covers(get_tree(), self)


## A Faint: all the stamina goes, and the wizard drops for FAINT_TIME seconds. They stand up with
## GET_UP stamina.
func faint(seconds := FAINT_TIME) -> void:
	if dead or fainted or is_likeness():
		return
	bear.end(true)  # the bear is knocked out of the wizard
	golem.end(true)
	fainted = true
	faint_left = seconds
	stamina = 0.0
	since_spend = 0.0
	pen.drop()
	Sfx.speak(self, WizardLook.hurt_sound(look), center())


func lava_proof() -> bool:
	return marks & OBSIDIAN != 0 if is_likeness() else obsidian_time > 0.0


## A soft shadow on the ground under the wizard. It shrinks and fades the higher the wizard is above
## the ground.
func _draw() -> void:
	WizardShow.shadow(self)


func _physics_process(delta: float) -> void:
	if Net.server_drives and WizardNet.is_mine(self):
		# the server drives this person's wizard; this machine predicts it (see WizardPredict)
		WizardPredict.step(self, delta)  # (the step ticks the coat and the bubbles, as anywhere)
		return
	if is_likeness():
		WizardNet.follow(self)
		coat.tick(delta)
		bubbles.tick()
		return
	if not minded:
		PerfTimer.begin(&"eyes")
		eyes.follow(delta)
		PerfTimer.end(&"eyes")
		if WizardNet.runs_on_records(self):
			# (what turns blows away and what holds the body are counted by the clock of what strikes
			# them, the server's: counted by their records they stood still while those were late)
			WizardBody.tick_safety(self, delta)
			WizardBody.tick_holds(self, delta)
			WizardHand.serve(self, delta)  # a person's wizard on the server runs on their records
			return
		WizardHand.mind_first(self, delta)
		WizardHand.mind_then(self, delta)
	minded = false
	# down, or in a block of ice: nothing is drawn and no step is taken, whoever's hand
	# the record came from
	if brain != null and (fainted or is_frozen()):
		pen.drop()
		pad.walk = 0.0
	WizardHand.use_chant_box(self)
	if not hand_read:
		WizardHand.read_hand(self)
	hand_read = false
	if pad.reads():
		WizardHand.read_underfoot(self)
	# the movement itself is one function, shared with replay and prediction (see WizardStep)
	WizardStep.tick(self, pad.record, delta)


## Out of its depth in a sea (see Pond.deep): the water holds the wizard up for a moment, and the
## call comes again each frame while it is there.
func swim() -> void:
	swim_time = 0.2


## A Push on the caster: they are shoved along the line for a moment.
func pull(force: Vector2, delta: float) -> void:
	if is_likeness() and not WizardNet.is_mine(self):
		return
	vine.knock_off()
	WizardMotion.free_from_ground(self)
	if WizardMotion.in_free_air(self):
		# Every pull was tuned against a shove shedding SHOVE_SHED each second. In the air it sheds only
		# AIR_DRAG, so the rest is taken off the pull itself
		# and a pull is no stronger in the air than it ever was; what is new is that the keys cannot walk
		# out of it.
		force.x = move_toward(force.x, 0.0, SHOVE_SHED - AIR_DRAG)
	launched = true
	shove += force * delta
	if WizardShow.uses_parts(self) and not replaying:
		pose.pulled(force)


## A shove from a thing in the world (a geyser's jet). The person's own copy takes it too, as it
## takes a slow, so the throw is not met only when the server's word arrives.
func push(impulse: Vector2) -> void:
	if is_likeness() and not WizardNet.is_mine(self):
		return
	vine.knock_off()
	WizardMotion.free_from_ground(self)
	launched = true
	shove = impulse
	if WizardShow.uses_parts(self) and not replaying:
		pose.shoved(impulse)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		keys.lose_hands()


func _process(delta: float) -> void:
	if WizardNet.is_person(self):
		# (the cursor is read every frame drawn, which may be oftener than a tick: see PersonInput)
		keys.sample()
	if not is_likeness():
		if Net.online():
			WizardNet.tell_others(self)
	elif (marks & STUCK != 0) != sunk:
		WizardSunk.sink(self, not sunk)  # as on the machine that drives it
	WizardShow.animate(self, delta)
	var wants_overlay := ((shown_words != "" or shown_stroke.size() >= 2)
		and not WizardNet.is_person(self))
	if wants_overlay or overlay.has_meta("drew"):
		overlay.set_meta("drew", wants_overlay)
		overlay.queue_redraw()


# --- A wizard that a brain plays
# -------------------------------------------------------------------------------


## Drops the spell being drawn, with a puff of sparks so a rival can see it was broken.
func _interrupt_cast() -> void:
	var hand := WizardHand.hand_of(self)
	if not (pen.active() or (hand != null and hand.is_drawing())):
		return
	pen.drop()
	if hand != null:
		hand.clear_stroke()
	_show_interrupt()
	# (how many of this person's records the server had read: what it has not read it never cast)
	Net.send(self, &"_show_interrupt", [NetInput.queue_in(Net.queues, peer).applied
		if Net.netserver and peer > 1 else -1])


@rpc("authority", "call_remote", "reliable")
func _show_interrupt(applied := -1) -> void:
	if applied >= 0 and WizardNet.is_mine(self) and is_likeness():
		# (the stroke drawn here, and any cast made ahead of it, is dropped too)
		cast_broken.emit(applied)
	var hands := center() + Vector2(WizardStance.turned(self) * 14.0, -16.0)
	Fx.burst(get_parent(), hands, cast_color, 14, 140.0, 0.4, true)
	FloatText.spawn(get_parent(), center() + Vector2(0, -44), "Interrupted!", Color("#d9b8ff"), 0.9)
	Sfx.cue("wizard", "misfire", center())


# --- In a network game (see Net)
# ---------------------------------------------------------------------------------------


func _enter_tree() -> void:
	var driver := peer if peer != 0 else multiplayer.get_unique_id()
	if Net.server_drives and peer != 0:
		driver = 1  # under --netserver the server drives every person's wizard (see WizardPredict)
	set_multiplayer_authority(driver)


## A blow shakes the screen of whoever plays this wizard, and nobody else's (owner, 2026-11-12: a
## screen shook whenever any wizard anywhere was hurt):
## the camera when it is this machine's person, the AI's own screen (Eyes) when a brain plays it.
func _shake_own_screen(amount: float) -> void:
	if WizardNet.is_person(self):
		GameCamera.shake_scene_camera(get_tree(), amount)
	if eyes != null:
		eyes.shake(amount)


## True for a likeness of a wizard another machine drives: it shows what that machine says and
## decides nothing itself.
func is_likeness() -> bool:
	return not is_multiplayer_authority()


## A punch thrown on another machine lands on this one (see `Punch`).
@rpc("any_peer", "call_remote", "reliable")
func _struck_by_a_punch(puncher: String) -> void:
	if not is_multiplayer_authority():
		return
	var from := get_parent().get_node_or_null(NodePath(puncher)) as Wizard
	if from == null or from.get_multiplayer_authority() != multiplayer.get_remote_sender_id():
		return
	MatchStats.of(self).strike(from)
	take_damage(Damage.from_the_striker(Punch.DAMAGE, from), false, false, null, from)
	MatchStats.of(self).strike(null)


## A creature or a wizard driven by another machine struck this wizard, which only the machine that
## drives this one can feel (see `Blows`). `striker` is who struck, by name. The blow lands even
## when this machine knows nobody by that name: a raised skeleton is numbered by its master's casts,
## and someone who came in after some of those counts fewer. Under the dedicated server nobody sends
## blows, since the server drives everyone.
@rpc("any_peer", "call_remote", "reliable")
func _struck_elsewhere(amount: int, school: String, throw: Vector2, stick: float,
	striker: String) -> void:
	if not is_multiplayer_authority() or Net.server_drives:
		return
	Blows.strike_wizard(self, amount,
		Blows.striker_named(self, striker, multiplayer.get_remote_sender_id()), school, throw, stick)


## This wizard struck a body another machine drives, which says what the blow really took (see
## MatchStats.hit). Under the dedicated server nobody sends this, since the server drives everyone.
@rpc("any_peer", "call_remote", "reliable")
func _struck_one_elsewhere(victim: String, amount: float, school: String, with: String,
		felled: bool) -> void:
	if not is_multiplayer_authority() or Net.server_drives:
		return
	var struck := Blows.striker_named(self, victim, multiplayer.get_remote_sender_id())
	if struck != null:
		MatchRecorder.blow(struck, self, with, amount)
	MatchStats.of(self).credit(self, struck, amount, school, felled)


## The dedicated server says what this person's wizard dealt with a blow, for their stats (see
## MatchStats).
@rpc("authority", "call_remote", "reliable")
func _dealt_a_blow(amount: float, school: String, felled: bool) -> void:
	var stats := MatchStats.of(self)
	stats.count_dealt(amount, school)
	stats.kills += 1 if felled else 0


## And what one took from them.
@rpc("authority", "call_remote", "reliable")
func _took_a_blow(amount: float) -> void:
	MatchStats.of(self).taken += amount


## The dedicated server says there was a blow this person's wizard took or struck, for their play
## log: the blow is struck there, and that server writes no log of its own (see BlowNews).
@rpc("authority", "call_remote", "reliable")
func _log_blow(victim: String, striker: String, with: String, amount: float,
		left: Variant) -> void:
	var world := get_parent()
	MatchRecorder.heard(self, world.get_node_or_null(NodePath(victim)) as Wizard,
		world.get_node_or_null(NodePath(striker)) as Wizard, with, amount, left)


## The machine that drives this wizard says it was hurt: the flash, the cry and the number, as
## there.
@rpc("authority", "call_remote", "unreliable_ordered")
func _show_hurt(amount: int) -> void:
	damaged.emit(amount)
	flash = 0.3
	Sfx.speak(self, WizardLook.hurt_sound(look), center())
	FloatText.spawn(get_parent(), center() + Vector2(0, -24), "-%d" % amount, Color("#ff5a5a"), 1.1)
