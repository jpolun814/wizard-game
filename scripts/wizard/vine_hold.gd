class_name VineHold
extends RefCounted

## A wizard hanging on a vine (Liana): W takes hold when it is at one, W and S climb, and Space or a
## sideways key lets go. Reached as `wizard.vine`.

const CLIMB_SPEED := 170.0  # how fast the wizard climbs a vine
const RETRY := 0.3  # after letting go, a vine cannot be grabbed again for this long

var wizard: Wizard
var _vine: Node2D  # the vine the wizard is hanging on, if any
# the wizard has hold of `_vine`: a vine that burned away is a freed node, and that compares as null
var _holds := false
var _cooldown := 0.0
var _moved := 0.0  # above zero for a moment after the wizard last climbed up or down


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## The hold and its clocks, as plain values for a snapshot (WizardState): the vine by its id here,
## for the record a tick keeps on this machine.
func timers() -> Dictionary:
	return {
		"vine": _vine.get_instance_id() if hanging() else 0,
		"holds": _holds,
		"cooldown": _cooldown,
		"moved": _moved
	}


## Sets the hold back to what timers() gave. A vine that has gone since is not held: the next climb
## steps off it, as from one that burns away.
func set_timers(t: Dictionary) -> void:
	_vine = instance_from_id(t["vine"]) as Node2D if is_instance_id_valid(t["vine"]) else null
	_holds = t["holds"]
	_cooldown = t["cooldown"]
	_moved = t["moved"]


func tick(delta: float) -> void:
	_cooldown -= delta
	_moved = maxf(_moved - delta, 0.0)


## True while the wizard hangs on a vine.
func hanging() -> bool:
	return _vine != null and is_instance_valid(_vine)


## True while the wizard goes up or down the vine they hang on (and not while they hang still).
func moving() -> bool:
	return _moved > 0.0


## Takes the whole frame's movement while the wizard is on a vine, and says so.
func climb() -> bool:
	var pad := wizard.pad
	var hands := wizard.global_position + Vector2(0, -20)
	var sideways := pad.sideways()
	if _holds and (not is_instance_valid(_vine) or not _vine.climbs_at(hands)):
		# the top of the vine, or it is gone: the wizard steps off it, at a walking pace the way a key
		# leans
		_let_go()
		WizardMotion.carry(wizard, sideways * Wizard.SPEED)
	var up := pad.record.climb
	var down := pad.record.down
	var letting_go := pad.record.let_go
	if not _holds:
		if _cooldown > 0.0 or not up:
			return false
		var hitbox := Touching.of(wizard)
		for vine in wizard.get_tree().get_nodes_in_group("climbables"):
			if vine.can_grab(hitbox, hands):
				_vine = vine
				_holds = true
				break
		if not _holds:
			return false
	if letting_go or absf(sideways) > 0.5:
		# Let go: a hop off the vine in the way the wizard was leaning.
		wizard.velocity = Vector2(sideways * Wizard.SPEED,
			Wizard.JUMP_VELOCITY * 0.6 if letting_go else 0.0)
		# the push off the vine is the speed it goes on with through the air
		WizardMotion.carry(wizard, sideways * Wizard.SPEED)
		_let_go()
		_cooldown = RETRY
		return false
	if down and wizard.is_on_floor():
		_let_go()
		_cooldown = RETRY
		return false
	# at once, not a slide onto the vine
	wizard.global_position.x = (_vine.vine_x() if absf(wizard.global_position.x - _vine.vine_x()) < 8.0
			else lerpf(wizard.global_position.x, _vine.vine_x(), 0.7))
	wizard.velocity = Vector2(0.0,
		(1.0 if down else 0.0) * CLIMB_SPEED - (1.0 if up else 0.0) * CLIMB_SPEED)
	if up != down:
		_moved = 0.15
	wizard.move_and_slide()
	return true


## A throw or a pull tears the wizard off the vine, and acts on them at once.
func knock_off() -> void:
	if not _holds:
		return
	_let_go()
	_cooldown = RETRY
	wizard.velocity = Vector2.ZERO


func _let_go() -> void:
	_vine = null
	_holds = false
