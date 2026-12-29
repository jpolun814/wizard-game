extends Node2D

## The portal the wizards came in by, giving way: it tears open high in the middle of the world,
## crackles with violet lightning, and then pulls every
## wizard still standing up and into it. It does not end the world itself: the world waits PULL
## seconds after calling pull() and goes on.

const GROW := 1.5          # seconds for the portal to open to its full size
# seconds the wizards take to be drawn in: a long climb, so it is a drift and not a snatch
const PULL := 8.0
const SIZE := 3.5          # how many times the size of a doorway portal it grows
const CRACKLE_COLOR := Color(0.55, 0.25, 1.0)  # the portal's violet

var _portal: Portal
var _t := 0.0
var _crackle := 0.0
# each wizard drawn in, and what it collided with before (no type: one that has fallen is freed)
var _pulled := {}
var _starts := {}  # body -> starting global_position for deterministic physics climb
var _pulling := false
var _pull_t := 0.0
var _trail := 0.0


func _ready() -> void:
	_portal = Portal.new()
	_portal.scale = Vector2.ONE * 0.2
	_portal.z_index = 5  # over the sky and anything in it
	add_child(_portal)
	_portal.open()
	Sfx.cue("portal_collapse", "portal_open", global_position, -2.0)
	create_tween().tween_property(_portal, "scale", Vector2.ONE * SIZE,
		GROW).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t += delta
	_crackle -= delta
	if _crackle <= 0.0:
		_crackle = lerpf(0.35, 0.06, clampf(_t / (GROW + PULL), 0.0, 1.0)) * Dice.looks.randf_range(0.6,
			1.4)
		var bolt := AnimatedSprite2D.new()
		var picture := PixelFx.lightning_name(200.0 * Dice.looks.randf_range(1.0, 2.2))
		bolt.sprite_frames = PixelFx.frames(picture, 24.0, false)
		bolt.material = Fx.additive()
		bolt.modulate = CRACKLE_COLOR
		# the bolt leaves from the portal
		bolt.offset = Vector2(0.0, -PixelArt.FX[picture]["size"].y * 0.5)
		bolt.rotation = Dice.looks.randf() * TAU
		bolt.z_index = 6
		bolt.animation_finished.connect(bolt.queue_free)
		add_child(bolt)
		bolt.play("default")
		if Dice.looks.randf() < 0.5:
			Sfx.cue("portal_collapse", "thunder", global_position, -14.0)
	_trail -= delta
	if _trail <= 0.0:
		_trail = 0.05
		for body: Variant in _pulled:
			if is_instance_valid(body):
				Fx.burst(get_parent(), body.global_position + Vector2(0.0, -30.0), CRACKLE_COLOR, 3, 80.0, 0.3,
					true)


func _physics_process(delta: float) -> void:
	if not _pulling:
		return
	_pull_t = minf(_pull_t + delta, PULL)
	var f := _pull_t / PULL
	var eased := f * f  # TRANS_QUAD, EASE_IN
	var goal := global_position + Vector2(0.0, 30.0)
	for body: Variant in _starts:
		if is_instance_valid(body) and not body.dead:
			body.global_position = (_starts[body] as Vector2).lerp(goal, eased)


## Draws these wizards into the portal: they rise through the world to it (slowly at first, then
## faster and faster), whole and solid, and can still cast and
## fight each other on the way up.
func pull(wizards: Array) -> void:
	var client_predicted := Net.server_drives and not Net.is_host()
	for body: Node2D in wizards:
		_pulled[body] = body.collision_mask
		# nothing in the way of the climb (a shot can still hit them: their own layer is kept)
		body.collision_mask = 0
		body.drawn = true  # the portal carries them: no walking, no falling
		# On a client under the dedicated server, let the server's snapshots drive the predicted
		# wizard's climb so a local curve never fights reconciliation for all 8 s (#454).
		if client_predicted and body is Wizard and not (body as Wizard).is_likeness():
			continue
		_starts[body] = body.global_position
	_pull_t = 0.0
	_pulling = true
	Sfx.cue("portal_collapse", "portal_enter", global_position, -2.0)


## Lets go of whoever it was drawing in, and closes: the match was won, and nobody leaves this
## world through it. They fall from where they had got to, out of any rock they were being carried
## through.
func let_go() -> void:
	_pulling = false
	_starts.clear()
	for body: Variant in _pulled:
		# (one that fell on the way up stays as the fallen are)
		if is_instance_valid(body) and not body.dead:
			body.collision_mask = _pulled[body]
			body.drawn = false
			body.global_position = (get_parent() as Arena).lifted_out_of_rock(body.global_position)
	queue_free()
