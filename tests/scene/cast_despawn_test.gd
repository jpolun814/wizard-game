extends GdUnitTestSuite
## Layer: scene. When the server's cast is over, the spawner tells a person's machine it was despawned, and what the cast made there
## ends too (CastSpawn._on_despawned -> CastNode.end_made): a node with its own way to end is ended, any other is freed.

class Ender:
	extends Node
	var ended := false

	func end() -> void:
		ended = true


func test_what_a_despawned_cast_made_ends_on_this_machine() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 5)
	var arena := host.current as Arena
	var ender := Ender.new()
	var plain := Node.new()
	arena.add_child(ender)
	arena.add_child(plain)
	var cast := CastNode.new()
	cast.made = [ender, plain]
	arena.casts.get_node("Casts").add_child(cast)
	arena.casts.get_node("Spawner").despawned.emit(cast)
	await SuiteRoom.frames(self, 2)
	assert_bool(ender.ended).override_failure_message("a node with its own end was not ended").is_true()
	assert_bool(is_instance_valid(plain) and not plain.is_queued_for_deletion()).override_failure_message("a plain node was not freed").is_false()
