class_name CaveLife
extends Node2D

## What lives in the great cavern of the underground world: crystals growing out of the ground that
## glow and light the dark round them,
## water dripping from the roof, stalactites that shake loose and fall on whoever walks under them
## (and grow back), and now and then a
## cave-in, where the roof rumbles and sheds heaps of rock, one to each stretch of the floor. Where
## the roof is comes from the same rule the
## world's builder used (WorldBuilder.ROOF_AIR); the cave-ins follow the world's age.

const CRYSTALS := ["res://art/props/crystal_1.png", "res://art/props/crystal_2.png",
	"res://art/props/crystal_3.png"]
const STALACTITES_EVERY := 11   # columns of the cavern between one stalactite and the next, about
const SHAKE := 0.9             # seconds a stalactite trembles before it lets go
const REGROW := 28.0           # seconds before it is back
const TRIGGER_WIDTH := 44.0    # how near across a wizard must walk under it
const CAVE_IN_PERIOD := 50.0
const CAVE_IN_FIRST := 30.0
const CAVE_IN_WARNING := 2.6
const CAVE_IN_ROCKS := 9
const CAVE_IN_SPREAD := 190.0
const CAVE_IN_EVERY := 840.0   # pixels of the cavern to each heap (see FallPlaces)
const SHAKE_REACH := 1000.0    # how far off, along the floor, a rock of it is felt

var floors := PackedInt32Array()  # the first solid row of each column, over the whole world
var first_column := 0             # the column the first of those is (the whole world, so 0)
var seed_value := 0
var seconds := 0.0                # the world's age: the world sets it each frame
var earth: Texture2D  ## the ground's own rock: the spikes are tinted to match it
var _tint := Color(0.62, 0.58, 0.7)

# {"sprite", "state": "hanging" | "shaking" | "gone", "wait", "home"}
var _hangers: Array[Dictionary] = []
var _slot := -1
var _dust := 0.0
var _fallen := 0  # how many rocks of each heap of this cave-in have come down


func _floor_y(x: float) -> float:
	var column := floori(x / float(ArenaGen.TILE)) - first_column
	return floors[clampi(column, 0, floors.size() - 1)] * float(ArenaGen.TILE)


## The y of the roof over a column, in pixels: where the rock's lower face is.
func roof_y(column: int) -> float:
	return (
		floors[clampi(column - first_column, 0, floors.size() - 1)]
		- WorldBuilder.ROOF_AIR - roundi(5.0 * sin(column / 17.0))
	) * float(ArenaGen.TILE)


func _ready() -> void:
	_tint = SpikeBed._tint_of(earth)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tile := float(ArenaGen.TILE)
	var column := first_column + 8
	var last := first_column + floors.size() - 8
	while column < last:
		var idx := column - first_column
		var floor_row := floors[idx]
		# skip steep edges and narrow ledges so crystals never overhang empty air
		if (idx <= 0 or idx >= floors.size() - 1 or absi(floors[idx - 1] - floor_row) > 1
				or absi(floors[idx + 1] - floor_row) > 1):
			column += rng.randi_range(4, 8)
			continue
		var x := (column + 0.5) * tile
		var ground := float(floor_row) * tile
		# verify actual carved terrain under the crystal's base so shafts/pits never leave it floating
		var parent := get_parent()
		if parent != null and parent.has_method("in_rock"):
			if (not parent.in_rock(Vector2(x - 16.0, ground + tile * 0.5))
					or not parent.in_rock(Vector2(x, ground + tile * 0.5))
					or not parent.in_rock(Vector2(x + 16.0, ground + tile * 0.5))):
				column += rng.randi_range(4, 8)
				continue
		var crystal := Sprite2D.new()
		crystal.texture = load(CRYSTALS[rng.randi() % CRYSTALS.size()])
		crystal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		crystal.offset = Vector2(0.0, -crystal.texture.get_height() * 0.5 + 2.0)
		crystal.flip_h = rng.randf() < 0.5
		crystal.position = Vector2(x, ground + 2.0)
		crystal.z_index = -1
		add_child(crystal)
		var light := PointLight2D.new()
		Fx.lamp(light)
		light.texture_scale = 300.0 / Fx.TEX_SIZE
		light.color = Color(0.45, 0.85, 1.0)
		light.energy = 0.9
		light.position = Vector2(x, ground - 24.0)
		light.shadow_enabled = false
		light.enabled = false
		add_child(light)
		var notifier := VisibleOnScreenNotifier2D.new()
		notifier.rect = Rect2(-320.0, -320.0, 640.0, 640.0)
		notifier.position = light.position
		notifier.screen_entered.connect(func() -> void: light.enabled = true)
		notifier.screen_exited.connect(func() -> void: light.enabled = false)
		add_child(notifier)
		column += rng.randi_range(14, 28)
	column = first_column + 8
	while column < last:
		var x := (column + 0.5) * tile
		var top := roof_y(column)
		var hanging := Sprite2D.new()
		hanging.texture = load("res://art/props/rock_spike_%d.png" % rng.randi_range(1, 3))
		hanging.flip_v = true
		hanging.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hanging.offset = Vector2(0.0, hanging.texture.get_height() * 0.5 - 8.0)
		hanging.position = Vector2(x, top)
		hanging.modulate = _tint
		hanging.z_index = 1
		add_child(hanging)
		_hangers.append({"sprite": hanging, "state": "hanging", "wait": 0.0, "home": hanging.position})
		if rng.randf() < 0.5:
			var drip := CPUParticles2D.new()  # water gathers at its tip and drops
			drip.position = Vector2(x, top + 16.0)
			drip.amount = 1
			drip.lifetime = 1.6
			drip.explosiveness = 0.0
			drip.direction = Vector2(0, 1)
			drip.spread = 0.0
			drip.initial_velocity_min = 0.0
			drip.initial_velocity_max = 0.0
			drip.gravity = Vector2(0, 700)
			drip.texture = Fx.tex("circle_05")
			drip.scale_amount_min = 3.0 / Fx.TEX_SIZE
			drip.scale_amount_max = 3.0 / Fx.TEX_SIZE
			drip.color = Color(0.7, 0.85, 1.0, 0.8)
			drip.local_coords = false
			drip.preprocess = rng.randf() * 1.6
			add_child(drip)
		column += maxi(4, STALACTITES_EVERY + rng.randi_range(-5, 5))


func _physics_process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(delta: float) -> void:
	_watch_stalactites(delta)
	_cave_in(delta)


func _watch_stalactites(delta: float) -> void:
	var wizards := SpellTargets.wizards(get_tree())
	for hanger in _hangers:
		var sprite: Sprite2D = hanger["sprite"]
		match hanger["state"]:
			"hanging":
				for wizard: Node2D in wizards:
					if _walks_under(wizard, sprite.position):
						hanger["state"] = "shaking"
						hanger["wait"] = SHAKE
						break
			"shaking":
				hanger["wait"] -= delta
				sprite.position = hanger["home"] + Vector2(Dice.looks.randf_range(-2.0, 2.0), 0.0)
				if hanger["wait"] <= 0.0:
					hanger["state"] = "gone"
					hanger["wait"] = REGROW
					sprite.visible = false
					var rock := FallingRock.new()
					# (set before it is added: it looks for the ground below when it arrives)
					rock.position = hanger["home"] + Vector2(0.0, 20.0)
					rock.tint = _tint
					get_parent().add_child(rock)
			"gone":
				hanger["wait"] -= delta
				if hanger["wait"] <= 0.0:
					hanger["state"] = "hanging"
					sprite.position = hanger["home"]
					sprite.visible = true


## Whether a wizard is under a stalactite, with no floor between: it hangs where its rock would
## fall on them, however high that is. The floor is looked for where the rock looks for it (see
## FallingRock), and afresh each time, since a pit may have been dug. A floor that slopes drops no
## more than the trigger's width from one side of it to the other.
func _walks_under(wizard: Node2D, home: Vector2) -> bool:
	var below := wizard.global_position - home
	if absf(below.x) >= TRIGGER_WIDTH or below.y <= 0.0:
		return false
	var floor_y := SpellTargets.ground_below(get_world_2d(), home + Vector2(0.0, 44.0)).y
	return wizard.global_position.y <= floor_y + TRIGGER_WIDTH


## The roof gives way: it rumbles and sheds dust over a spot in each stretch of the cavern, and then
## the rocks come down there. The spots and the rocks are the same on every machine.
func _cave_in(delta: float) -> void:
	if seconds < CAVE_IN_FIRST:
		return
	var slot := int((seconds - CAVE_IN_FIRST) / CAVE_IN_PERIOD)
	var into := seconds - CAVE_IN_FIRST - slot * CAVE_IN_PERIOD
	if slot != _slot:
		_slot = slot
		_fallen = 0
	if into < CAVE_IN_WARNING:
		_dust -= delta
		if _dust <= 0.0:
			_dust = 0.2
			for x: float in _spots().values():
				var at := x + Dice.looks.randf_range(-CAVE_IN_SPREAD, CAVE_IN_SPREAD)
				Fx.smoke(get_parent(), _under_roof(at, 20.0), Color(0.5, 0.47, 0.45, 0.6), 2, 40.0, -20.0)
	elif _fallen < CAVE_IN_ROCKS and into >= CAVE_IN_WARNING + _fallen * 0.16:
		var spots := _spots()
		for stretch: int in spots:
			var dice := Dice.at(self).of(["cave-in rock", _slot, stretch, _fallen])
			_drop(spots[stretch] + dice.randf_range(-CAVE_IN_SPREAD, CAVE_IN_SPREAD))
		_fallen += 1


## Where this cave-in comes down in each stretch of the cavern that a wizard is near: {the stretch:
## the x of its middle}.
func _spots() -> Dictionary:
	var out := {}
	var near := FallPlaces.near_wizards(get_tree(), floors.size(), CAVE_IN_EVERY)
	for stretch: int in near:
		out[stretch] = Dice.at(self).of(["cave-in", _slot, stretch]).randf_range(near[stretch].x,
			near[stretch].y)
	return out


func _drop(x: float) -> void:
	var rock := FallingRock.new()
	rock.position = _under_roof(x, 24.0)
	rock.tint = _tint
	get_parent().add_child(rock)
	GameCamera.shake_near(get_tree(), Vector2(x, _floor_y(x)), 0.15, SHAKE_REACH)


## A place this far under the roof.
func _under_roof(x: float, below: float) -> Vector2:
	return Vector2(x, roof_y(floori(x / float(ArenaGen.TILE))) + below)
