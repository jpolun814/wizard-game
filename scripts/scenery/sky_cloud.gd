class_name SkyCloud
extends Node2D

## A cloud of the sky world (`13_special_worlds.md`). The wizards fall, so the clouds go up past
## them: where one is at a world age is worked out from its home, its rate of rise
## and that age alone (`seconds`, told every frame by the world), so every machine of a match has
## the same clouds in the same places, and a cloud that has gone
## off the top comes round again at the bottom.
##
## A plain cloud hides whoever is in it by being drawn in front of them, so densely that too little
## shows through to make them out. Its picture is all there is to the hiding (see `lets_through`):
## whoever sticks out of it is seen.
## A thundercloud (`storm`) is the same in gray. Every few seconds it flashes, and a moment later a
## bolt comes down: whoever is inside the cloud is shocked, and so
## is whoever is under the bolt, which falls out of the cloud at a place the seed and the world's
## age have picked, as far as a little way outside it.
## The flash and a crackle of sparks where the bolt will land show it a moment before, so a person
## can steer round it.

const NORMAL := [preload("res://art/props/cloud_snow_big_sky.png"),
	preload("res://art/props/cloud_snow_small_1_sky.png"),
	preload("res://art/props/cloud_snow_small_2_sky.png")]
const STORMY := [preload("res://art/props/cloud_storm_big_sky.png"),
	preload("res://art/props/cloud_storm_small_1_sky.png"),
	preload("res://art/props/cloud_storm_small_2_sky.png")]
const WARNING := 0.9       # seconds between the flash and the bolt
const SHOCK := 10          # what everyone inside a thundercloud takes from each bolt
# and what they take each second they stay in it, between bolts (owner, 2026-11-12: sitting in one
# did nothing they could feel)
const CRACKLE := 4
const CRACKLE_EVERY := 1.0
const BOLT := 22           # and what the bolt itself does to whoever it comes down on
const STRIKE_HEIGHT := 400.0  # and how tall: the picture of the strike, twice its size
# how much of the cloud's width a bolt may come out of: it comes out of the body of the cloud, never
# out of the open sky beside it (owner, 2026-11-12)
const UNDER := 0.75
# how each is drawn: dense enough that less comes through than it takes to make anyone out
# (Eyes.SEEN_UNLIT)
const PLAIN_TINT := Color(0.86, 0.9, 1.0, 0.9)
const STORM_TINT := Color(0.78, 0.8, 0.86, 0.9)
# a cloud farther than this from every wizard throws nothing: no one is there to be struck
const NEAR := 2200.0

var storm := false
var kind := 0              # which picture: 0 is the big one
var seed_value := 0
var home := Vector2.ZERO   # where it is at world age zero
var rise := 40.0           # pixels a second it goes up
var side := 0.0            # pixels a second it drifts sideways
var span := Rect2()        # the room it moves in: it comes round again at the bottom
var period := 5.0          # seconds between bolts (a thundercloud)
var phase := 0.0           # where in that it begins
var seconds := 0.0         # the world's age, told every frame
var _sprite: Sprite2D
var _flash := 0.0
var _fired := -1
var _warned := -1
var _strip := Rect2()      # where the coming bolt will fall, while it is warned of
var _echo := 0.0


func _ready() -> void:
	add_to_group("lightning")  # its bolts and sparks are lightning, not fire (Damage.kind_of)
	z_index = 5  # in front of the wizards
	add_to_group("covers")
	if storm:
		add_to_group("thunderclouds")
		add_to_group("danger")
	_sprite = Sprite2D.new()
	var pictures: Array = STORMY if storm else NORMAL
	_sprite.texture = pictures[kind]
	_sprite.modulate = STORM_TINT if storm else PLAIN_TINT
	add_child(_sprite)
	_fired = _count()
	_place()


func _count() -> int:
	return floori((seconds + phase) / period)


## Where the cloud is at the world's age.
func _place() -> void:
	var x := span.position.x + fposmod(home.x - span.position.x + side * seconds, span.size.x)
	var y := span.position.y + fposmod(home.y - span.position.y - rise * seconds, span.size.y)
	global_position = Vector2(x, y)


## What an AI wizard that sees it keeps of it (`Sighting`): the room it took up.
func sight_facts() -> Dictionary:
	return {"region": region(), "at": global_position, "kind": kind}


## The shape of a cloud as it is drawn, round its middle: what stings whoever touches it.
static func shape_of(which: int, stormy: bool) -> Drawn:
	var picture: Texture2D = (STORMY if stormy else NORMAL)[which]
	return Drawn.of([picture], -picture.get_size() * 0.5)


func _touches(hitbox: Touching) -> bool:
	return shape_of(kind, storm).meets(hitbox, Transform2D(0.0, global_position))


## The room the cloud takes up now: a little less than its picture, which has soft edges.
func region() -> Rect2:
	var size := _sprite.texture.get_size() * 0.78
	return Rect2(global_position - size * 0.5, size)


func _process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_process_body(delta)
	PerfTimer.end(&"scenery")


## The body of _process (the wrapper above times it for the performance recorder).
func _process_body(delta: float) -> void:
	_place()
	if not storm:
		return
	var now := _count()
	var into := fposmod(seconds + phase, period)
	if into >= period - WARNING and _warned < now + 1 and _near_a_wizard():
		_warned = now + 1
		_warn(now + 1)
	if now > _fired:
		_fired = now
		if _near_a_wizard():
			_strike(now)
	if into < period - CRACKLE_EVERY:
		# (not in the second before a bolt: a wizard stung then would be spared the bolt, which falls
		# within the moment after a hit)
		_crackle()
	_flash = maxf(_flash - delta * 2.0, 0.0)
	var warning := clampf((into - (period - WARNING)) / WARNING, 0.0, 1.0)
	# it flickers, faster and brighter as the bolt nears
	var pulse := 0.5 + 0.5 * sin(seconds * 30.0) if warning > 0.0 else 0.0
	_sprite.modulate = STORM_TINT.lerp(Color(1.4, 1.4, 1.2, 0.95),
		maxf(warning * pulse * 0.8, _flash))
	if warning <= 0.0:
		_strip = Rect2()
	elif _warned == now + 1:
		# (the cloud goes on rising: the place under the bolt goes with it)
		_strip = _strip_for(_warned, global_position)
		_echo -= delta
		if _echo <= 0.0:
			_echo = 0.25
			Fx.burst(get_parent(), _strip.end - Vector2(_strip.size.x * 0.5, 0.0), Color("#fff2a0"), 6, 70.0,
				0.4, true, "spark_04")


func _near_a_wizard() -> bool:
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if not wizard.dead and wizard.global_position.distance_to(global_position) < NEAR:
			return true
	return false


## Where bolt number n falls, from the seed and n alone: [x, the y its foot stands on], from the
## cloud's middle. It comes down out of the cloud.
func bolt_at(n: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + n * 7919
	var reach := region().size.x * 0.5 * UNDER
	# the picture of the bolt is STRIKE_HEIGHT tall: its top is then in the cloud, a little over its
	# middle
	var drop := STRIKE_HEIGHT - rng.randf_range(20.0, 70.0)
	return Vector2(rng.randf_range(-reach, reach), drop)


## The strip of sky a bolt comes down in, for a bolt that lands at a point of the cloud's own space.
func _strip_for(n: int, center: Vector2) -> Rect2:
	var at := bolt_at(n)
	var foot := Vector2(center.x + at.x, center.y + at.y)
	# (as thick as the bolt is drawn, and on to where its picture ends, a little under its foot)
	return Rect2(foot.x - Jolt.THICK * 0.5, foot.y - STRIKE_HEIGHT, Jolt.THICK, STRIKE_HEIGHT + 6.0)


## The flash that tells of the bolt to come: the cloud flickers (see _process) and sparks crackle
## where it will fall.
func _warn(n: int) -> void:
	_strip = _strip_for(n, global_position)
	_echo = 0.0
	Fx.burst(get_parent(), global_position, Color("#fff2a0"), 8, 120.0, 0.5, true, "spark_04")
	Sfx.cue("sky_cloud", "spark", global_position, -16.0)


## The bolt: everyone in the cloud is shocked, and everyone under the bolt is struck.
func _strike(n: int) -> void:
	var strip := _strip_for(n, global_position)
	_flash = 1.0
	var foot := strip.end - Vector2(strip.size.x * 0.5, 0.0)
	# (the whole length from the cloud, not a short picture on the foot of it)
	BoltLine.lay(get_parent(), Vector2(foot.x, strip.position.y), foot + Vector2(0.0, 6.0),
		BoltLine.BOLTS, 0.35)
	Fx.impact(get_parent(), foot, Color("#ffe85a"), 50.0)
	Sfx.cue("sky_cloud", "thunder", foot, -8.0)
	GameCamera.shake_scene(get_tree(), 0.12)
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard.is_likeness():
			continue  # the machine that drives it says what a bolt does to it
		var body := wizard.center()
		var hitbox := Touching.of(wizard)
		if hitbox.meets_box(strip):
			HarmClock.count_from(self, wizard, CRACKLE_EVERY, true)
			SpellTargets.hurt(wizard, BOLT, "Fire", false, false, self)
			Fx.burst(get_parent(), body, Color("#ffe85a"), 10, 180.0, 0.3, true, "spark_04")
		elif _touches(hitbox):
			HarmClock.count_from(self, wizard, CRACKLE_EVERY, true)
			SpellTargets.hurt(wizard, SHOCK, "Fire", false, false, self)
			Fx.burst(get_parent(), body, Color("#ffe85a"), 6, 140.0, 0.3, true, "spark_04")
	_strip = Rect2()


## The air inside a thundercloud is full of sparks: whoever gets into it is stung, and again each
## second they stay. A bolt counts as that second's sting (`_strike`): the moment of safety after it
## would swallow one that fell due then.
func _crackle() -> void:
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		# (the machine that drives a likeness says what the cloud does to it)
		if (wizard.is_likeness() or not _touches(Touching.of(wizard))
				or not HarmClock.due_from(self, wizard, CRACKLE_EVERY, true)):
			continue
		SpellTargets.hurt(wizard, CRACKLE, "Fire", false, false, self)
		Fx.burst(get_parent(), wizard.center(), Color("#ffe85a"), 5, 120.0, 0.3, true, "spark_04")
		Sfx.cue("sky_cloud", "spark", wizard.center(), -14.0)


## A thundercloud, and the place a bolt it has warned of will fall, are dangerous (the wizards keep
## out of them).
func danger_at(point: Vector2) -> bool:
	return (storm
			and (shape_of(kind, storm).would_touch(Transform2D(0.0, global_position), point)
				or (_strip.size != Vector2.ZERO and SupposedWizard.would_touch_box(_strip, point))))


## Where the cloud's picture lies: nowhere else does it cover anything.
func drawn_box() -> Rect2:
	var size := _sprite.texture.get_size()
	return Rect2(global_position - size * 0.5, size)


## How much of what is at a point shows through the cloud drawn over it (see Sight).
func lets_through(point: Vector2) -> float:
	return PictureCover.lets_through(_sprite, point)
