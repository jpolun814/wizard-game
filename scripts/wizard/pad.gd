class_name Pad
extends RefCounted

## What is asked of a wizard's body this tick: the `InputRecord` of the tick, whoever made it (a person's keys and mouse, `PersonInput`; a brain's thinking; a record
## played back). The body (walking, climbing, swimming, flying, punching) reads only this, and so does not have to know which it is. A brain sets what it asks on the
## record through here; edges (a jump, a drop, a punch) last the one tick. Reached as `wizard.pad`.

var wizard: Wizard
var record := InputRecord.new()  # what this tick asks


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## The tick is over: what was asked as an edge was read by the body and is spent, what is held (a walk, a climb) goes on until it is changed.
func end_tick() -> void:
	record.clear_edges()


## Takes a record made elsewhere for this tick (a person's keys, or one played back).
func take(made: InputRecord) -> void:
	record = made


# What a brain holds, set as a person holds a key (these are the record's own, read and written here).
var walk: float:
	get:
		return record.walk
	set(value):
		record.walk = value
var climb: bool:
	get:
		return record.climb
	set(value):
		record.climb = value
var let_go: bool:
	get:
		return record.let_go
	set(value):
		record.let_go = value
var fly: float:
	get:
		return record.fly
	set(value):
		record.fly = value
var dive: bool:
	get:
		return record.dive
	set(value):
		record.dive = value


## A jump is asked for, as the key asks: `strength` is how much of a full jump it is (a person's is all of it).
func jump(strength := 1.0) -> void:
	record.jump = true
	record.jump_strength = strength


## S held on the ground, which a brain does for the one tick it needs to go down through a wooden platform.
func drop_through() -> void:
	record.drop = true


## The mouse buttons asked for this tick, as SpellData bits (a wild shape's claw, slam and smash are these: a click while the body has that shape).
func press(buttons: int) -> void:
	record.buttons |= buttons


## Whether a mouse button is down this tick.
func held(button: int) -> bool:
	return record.buttons & button != 0


## A swing of the fist is asked for (the P key).
func punch() -> void:
	record.punch = true


## The speed along the ground the body is asked for, held to what it can do.
func walking(limit: float) -> float:
	return clampf(record.walk, -1.0, 1.0) * limit


## Which way the body is leaned, -1 to 1.
func sideways() -> float:
	return clampf(record.walk, -1.0, 1.0)


func wants_up() -> bool:
	return record.climb


func wants_down() -> bool:
	return record.down


func lets_go() -> bool:
	return record.let_go


func dives() -> bool:
	return record.dive


## Up and down through the air: -1 up, 1 down.
func flying_ask() -> float:
	return clampf(record.fly, -1.0, 1.0)


## The jump key went down this tick.
func jump_pressed() -> bool:
	return record.jump


## How much of a full jump is wanted.
func jump_strength() -> float:
	return record.jump_strength


func jump_released() -> bool:
	return record.jump_released


## The wizard stands down through a wooden platform.
func drops() -> bool:
	return record.drop


## Tab is pressed to read the page underfoot.
func read() -> void:
	record.read = true


## The punch key went down this tick.
func punches() -> bool:
	return record.punch


## Tab went down this tick, and means to read the page under the wizard.
func reads() -> bool:
	return record.read
