extends GdUnitTestSuite
## Layer: unit (reads the project's InputMap, opens no scene). The controls table in CLAUDE.md, as a test.
## Here: each action the table names is bound to the key it names, and no key is bound to two actions except W, which is jump and climb on
## purpose (CLAUDE.md: "W at a vine climbs").
## Limit: this proves the keys are bound, not how they feel to press. P is read by the game straight from the keyboard (person_input.gd), not
## through the InputMap, so it is checked in the code of that file instead.

## The action each key is meant to press (CLAUDE.md, Controls). Keys are checked by their keycode or their physical keycode.
const BINDINGS := {
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"jump": [KEY_W, KEY_SPACE],
	"move_down": [KEY_S],
	"book": [KEY_TAB],
	"start_ritual": [KEY_ENTER],
	"mute": [KEY_M],
	"pause": [KEY_ESCAPE],
	"debug_menu": [KEY_F1],
}
const SHARED_ON_PURPOSE := {KEY_W: ["jump", "move_up"]}  # W jumps, and climbs a vine (move_up)


func _keys_of(action: String) -> Array:
	var keys := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			keys.append(event.keycode)
			keys.append(event.physical_keycode)
	return keys


func test_every_action_in_the_controls_table_is_bound_to_its_key() -> void:
	var problems := PackedStringArray()
	for action in BINDINGS:
		if not InputMap.has_action(action):
			problems.append("%s: no such action in the InputMap" % action)
			continue
		var keys := _keys_of(action)
		for key in BINDINGS[action]:
			if not keys.has(key):
				problems.append("%s is not bound to %s" % [action, OS.get_keycode_string(key)])
	assert_array(problems).override_failure_message("%d controls are not as the table says:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_no_key_is_bound_to_two_actions_except_the_ones_meant_to_share() -> void:
	var owners := {}
	for action in InputMap.get_actions():
		var text := str(action)
		if text.begins_with("ui_"):
			continue  # (the engine's own interface actions)
		for key in _keys_of(text):
			if key == 0:
				continue
			if not owners.has(key):
				owners[key] = []
			if not owners[key].has(text):  # (an action with the keycode and the physical key both set is still one action)
				owners[key].append(text)
	var problems := PackedStringArray()
	for key in owners:
		var sharing: Array = owners[key]
		if sharing.size() < 2:
			continue
		var allowed: Array = SHARED_ON_PURPOSE.get(key, [])
		var extra := sharing.filter(func(name: String) -> bool: return not allowed.has(name))
		if not extra.is_empty() or sharing.size() > allowed.size() and not allowed.is_empty():
			problems.append("%s is bound to %s" % [OS.get_keycode_string(key), ", ".join(sharing)])
	assert_array(problems).override_failure_message("keys bound to more than one action:\n  %s" % "\n  ".join(problems)).is_empty()
