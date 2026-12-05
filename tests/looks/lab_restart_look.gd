extends Node

## The waiting room's width before and after a restart (R): it must come out the same. (Needs a window; pass --audio-driver Dummy.)


var _host: MatchHost


func _ready() -> void:
	var tree := get_tree()
	var first: Node = load("res://scenes/lab.tscn").instantiate()
	_host = MatchHost.new()
	tree.root.add_child(_host)
	first.host = _host
	_host.current = first
	_host.add_child(first)
	for k in 30:
		await tree.process_frame
	_report("first")
	_host.reload()
	for k in 40:
		await tree.process_frame
	_report("after R")
	tree.quit()


func _report(label: String) -> void:
	var ponds := get_tree().get_nodes_in_group("ponds")
	var lab := _host.current
	print(label, ": right wall ", lab.gen.right_wall, ", chunks ", lab.gen.chunk_count, ", scene ", lab.name)
