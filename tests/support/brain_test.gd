extends GutTest

## An AI wizard in the waiting room with nobody about, for the tests of what it knows and chooses:
## its body stands still, and its brain is asked by hand.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _me: Wizard
var _brain: WizardBrain
var _rival: Wizard


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	# (out of the way, and stopped: left to fall it gathered speed from test to test till it died,
	# and the lab reloaded under whatever test was running)
	_lab.player.global_position = Vector2(-9000.0, -9000.0)
	_lab.player.velocity = Vector2.ZERO
	_me = _wizard_at(TestStage.floor_spot(_lab, -10))
	_brain = WizardBrain.new(_me)
	_me.brain = _brain
	_rival = null
	await wait_physics_frames(2)
	_me.eyes.snap()


func after_each() -> void:
	for node: Node in _lab.get_tree().get_nodes_in_group("mobs"):
		node.free()
	for node: Node in _lab.get_tree().get_nodes_in_group("decoys"):
		node.free()
	_me.free()
	if is_instance_valid(_rival):
		_rival.free()


## A wizard who does nothing of their own accord, standing at `feet`.
func _wizard_at(feet: Vector2) -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.human = false
	_lab.add_child(wizard)
	wizard.set_physics_process(false)
	wizard.global_position = feet
	return wizard


func _creature_at(feet: Vector2) -> Mob:
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = "basic"
	_lab.add_child(mob)
	mob.global_position = feet
	return mob


## The names of the spells offered against creatures.
func _against_creatures() -> Array:
	_brain.clock += 5.0
	_brain.picture.refresh()
	var ready := SpellData.that_strike().filter(_brain.ready_to_cast)
	var out: Array[Dictionary] = []
	_brain.hands._creatures(out, ready)
	return out.map(func(option: Dictionary) -> String: return option["name"])
