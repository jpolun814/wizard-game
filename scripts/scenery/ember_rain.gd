class_name EmberRain
extends Node

## During an ash storm of the ashlands, lumps of glowing rock fall out of the sky here and there and
## burn where they land (they are the
## volcanoes' own LavaBall). Each stretch of the world has its own, from places the world's seed and
## age pick, so they are the same on every machine.

const SLOT := 1.1       # seconds between one fall and the next
const EACH := 2         # how many fall in a stretch of the world at once
const STRETCH := 1200.0 # and how wide a stretch is (see FallPlaces)
const SKY := 480.0      # how far above the ground it starts

var squall: Squall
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
	var tile := float(ArenaGen.TILE)
	var near := FallPlaces.near_wizards(get_tree(), floors.size(), STRETCH)
	for stretch: int in near:
		var dice := Dice.at(self).of(["ember", slot, stretch])
		for k in EACH:
			var x := dice.randf_range(near[stretch].x, near[stretch].y)
			var lump := LavaBall.throw(get_parent(), Vector2(x, floors[int(x / tile)] * tile - SKY),
				Vector2(dice.randf_range(-40.0, 40.0), 60.0))
			lump.burns_ground = false
