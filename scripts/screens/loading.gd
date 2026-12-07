class_name Loading
extends Control

## Shown while the world builds, which takes a few seconds and stops the window drawing: the screen
## is drawn first, then the world is
## loaded, so the wait shows the seed's incantation on a dark page and not a blank window.

const WORLD := "res://scenes/world.tscn"
const SCREEN := "res://scenes/loading.tscn"

var host: MatchHost  # what shows the scene, and carries a match from scene to scene (see MatchHost)

func _ready() -> void:
	if host.state.quiet_loading:
		host.state.quiet_loading = false
		$Box.hide()
		$Dark.color = Color.BLACK
	var words: Label = $Box/Words
	words.text = Incantation.words_for(host.state.next_seed) if host.state.next_seed >= 0 else ""
	# two frames, so the screen is on the display before the world blocks it
	await get_tree().process_frame
	await get_tree().process_frame
	host.go(WORLD)
