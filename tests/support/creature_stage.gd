class_name CreatureStage
extends GutTest

## A stretch of the lab's flat floor to stand creatures, wizards, decoys and walls on, cleared after
## each test. Tests of creatures extend it.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _spot: Vector2


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_spot = TestStage.floor_spot(_lab, -20)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	# (the lab's own wizard stands out of everything's sight unless a test asks for it)
	_lab.player.set_physics_process(false)
	_put_player(Vector2(4000.0, -3000.0))


func after_each() -> void:
	for group: String in ["mobs", "decoys", "walls", "rocks", "climbables", "shots"]:
		for node: Node in _lab.get_tree().get_nodes_in_group(group):
			if not String(node.name).begins_with("Target") and not node.has_meta(&"lab"):
				node.queue_free()
	await wait_physics_frames(2)


func _put_player(off: Vector2) -> void:
	TestStage.reset_wizard(_lab.player, _spot + off)
	_lab.player.grace = 0.0


func _wizard(off: Vector2) -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.human = false
	wizard.position = _spot + off
	_lab.add_child(wizard)
	wizard.set_physics_process(false)
	return wizard


func _mob(kind: String, off := Vector2.ZERO, setting := {}) -> Mob:
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = kind
	mob.position = _spot + off
	for key: String in setting:
		mob.set(key, setting[key])
	_lab.add_child(mob)
	return mob


func _picture(mob: Mob) -> AnimatedSprite2D:
	return mob.get_node("Visual")


func _decoy(off: Vector2) -> Decoy:
	var decoy := Decoy.new()
	decoy.state = _lab.state
	decoy.position = _spot + off
	_lab.add_child(decoy)
	return decoy


func _wall(off: Vector2) -> StoneWall:
	var wall := StoneWall.new()
	wall.wall_length = 120.0
	wall.wall_texture = _lab.earth_texture()
	_lab.add_child(wall)
	wall.setup("Stone Wall", _spot + off, -PI * 0.5)
	return wall
