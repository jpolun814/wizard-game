class_name CheckEnd
extends RefCounted
## How a check ends. Played alone, a check quits the game with its exit code, as it always did. Played in a batch (tests/tools/batch_run.tscn: many checks
## one after another in one process, so that the game starts once and not once for each) it tells the batch that it has ended and with what code, and the batch
## goes on to the next. A check says it is over through here and nowhere else; nothing else in it knows which of the two it is in.

const BATCH := &"check_batch"   # the meta of the window's root that the batch sets while it runs


static func quit(node: Node, code: int = 0) -> void:
	var root := node.get_tree().root
	if root.has_meta(BATCH):
		var batch: Object = root.get_meta(BATCH)
		batch.call(&"ended", node, code)
	else:
		node.get_tree().quit(code)
