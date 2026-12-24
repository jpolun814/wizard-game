class_name EmberRain
extends Node

## During an ash storm of the ashlands, lumps of glowing rock fall out of the sky here and there and
## burn where they land (they are the
## volcanoes' own LavaBall). They fall near each person, from places the world's
## seed and age pick.

const SLOT := 1.1       # seconds between one fall and the next
const STRETCH := 1200.0  # so many lumps fall at once in each stretch of the world this wide...
const LUMPS := 2         # ...that has a person in it (see NearPeople)
const SKY := 480.0      # how far above the ground it starts

var squall: Squall
var seed_value := 0
var floors := PackedInt32Array()

var _slot := -1


func _physics_process(_delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(_delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(_delta: float) -> void:
	if squall == null or squall.level() < 0.4:
		return
	var slot := int(squall.seconds / SLOT)
	if slot == _slot:
		return
	_slot = slot
	for stretch in NearPeople.stretches(get_tree(), STRETCH):
		_rain_on(slot, stretch)


func _rain_on(slot: int, stretch: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, slot, stretch])
	var tile := float(ArenaGen.TILE)
	for k in LUMPS:
		var x := (stretch + rng.randf()) * STRETCH
		var column := clampi(int(x / tile), SurfaceGen.MARGIN + 4, floors.size() - SurfaceGen.MARGIN - 4)
		var lump := LavaBall.throw(get_parent(), Vector2(x, floors[column] * tile - SKY),
			Vector2(rng.randf_range(-40.0, 40.0), 60.0))
		lump.burns_ground = false
