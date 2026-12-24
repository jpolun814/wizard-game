class_name RitualInput
extends CanvasLayer

## The typed incantation box on the screen of the person at this machine. The person types a ritual
## from memory; what they type goes to their wizard's `ChantBox`
## (as keys on the tick's record), which works out which ritual it is from the text. Accuracy (edit
## distance against the closest known incantation) sets how strong
## the ritual is. The incantations aren't shown here. This is only the picture of that box and the
## keys that fill it: it shows when the wizard's box is open, and a
## person's Enter and Esc are asked of the box as keys. The words of the waiting room (a world's
## name, a level, the wizard maker) are heard here, on this machine.

## Four words of a world's name were typed (see Incantation); the waiting room tunes its portal to
## them.
signal seed_spoken(text: String)
## The words that open the wizard maker were said (only where something listens for them: see
## likeness_listens).
signal likeness_spoken
## The room's level chant was said: the level it names, from one to nine.
signal level_spoken(level: int)

## "kind" is "ritual" (has an effect) or "toggle" (shows or hides a HUD module). Neither costs
## stamina.
## `helps`: what a chant does for the one who says it, in the game's own figures, for the AI wizards
## to weigh (`SelfModel`; nothing there names a chant).
const RITUALS := {
	"minimap": {"kind": "toggle", "module": "minimap", "name": "Rite of the Land",
		"text": "terram ostende"},
	"insight": {"kind": "toggle", "module": "insight", "name": "Chant of Insight",
		"text": "hostes vide"},
	"boundless": {"kind": "ritual", "name": "Blessing of the Wellspring",
		"text": "vires fluant", "helps": {"endless": 20.0}},
	"double_jump": {"kind": "ritual", "name": "Blessing of Skystep",
		"text": "volo iterum",
			"parts": [{"where": "self", "for": 20.0, "does": [{"do": "state", "state": "extra_jump"}]}]},
	"rift": {"kind": "ritual", "name": "Incantation of the Fool's Gate",
		"text": "locum muta"},
	"haste": {"kind": "ritual", "name": "Charm of Swift Feet",
		"text": "celeriter curre", "helps": {"haste": 20.0},
			"parts": [{"where": "self", "for": 20.0, "does": [{"do": "state", "state": "hasted"}]}]},
	"deep_breath": {"kind": "ritual", "name": "Blessing of the Deep Breath",
		"text": "teneo"},
	"dowsing": {"kind": "ritual", "name": "Chant of Dowsing",
		"text": "paginam quaero"},
	"scrying_eye": {"kind": "toggle", "module": "scrying_eye", "name": "Chant of the Scrying Eye",
		"text": "oculum mitto", "helps": {"finds": 20.0}},
	"darkvision": {"kind": "ritual", "name": "Charm of Darkvision",
		"text": "melius in tenebris video", "helps": {"light": 3600.0, "follows": true}},
	# The ways to heal that are said: from the quick and small to the long and great (`Mending`, owner
	# 2026-11-22).
	"mending": {"kind": "ritual", "name": "Charm of Mending", "text": "sana me",
		"helps": {"heal": Mending.MENDING_GIVES}},
	"rest": {"kind": "ritual", "name": "Psalm of Rest", "text": "quiesce paulum",
		"helps": {"heal_rate": 3.0, "heal_for": 3600.0, "still": true}},
	"recovery": {"kind": "ritual", "name": "Charm of Recovery", "text": "redde quod ereptum",
		"helps": {"gives_back": Mending.RECOVERY_MOST}},
	"stitch": {"kind": "ritual", "name": "Chant of the Bloody Needle", "text": "suere vulnera mea",
		"helps": {"per_hit": Mending.STITCH_PER_HIT, "for": Mending.STITCH_SECONDS}},
	"gamble": {"kind": "ritual", "name": "Chant of the Cast Die", "text": "alea iacta est",
		"helps": {"stake": Mending.GAMBLE_STAKE, "odds": Mending.GAMBLE_ODDS}},
	"long_rest": {"kind": "ritual", "name": "Long Rest", "text": "honc shue honc shue",
		"helps": {"heal_rate": Mending.SLEEP_RATE, "heal_for": 3600.0, "sleeps": true}},
	"second_chance": {"kind": "ritual", "name": "Resurrection",
		"text": "si cadam iterum surgam et iterum vivam in luce mea",
			"helps": {"rescue": Mending.SECOND_CHANCE_SHARE}},
	"restoration": {"kind": "ritual", "name": "Prayer of Restoration",
		"text": "vulnera mea sanentur et vires meae redeant dum corpus totum integrum fiat",
			"helps": {"heal": Mending.RESTORATION_GIVES}},
}
const LIKENESS_WORDS := "faciem meam muta"
## The nine words that set the level of the sparring room, one for each level from one to nine.
## DRAFT: the owner confirms these words before they ship.
const LEVEL_WORDS := ["unus", "duo", "tres", "quattuor", "quinque", "sex", "septem", "octo",
	"novem"]
const BACKFIRE_BELOW := 0.6  # accuracy under this misfires
const FULL_POWER_AT := 0.9   # accuracy at or above this is full power

var likeness_listens := false  # the waiting room turns this on; in a match the words mean nothing
# on while the player stands where the level is chosen (the room turns it on and off)
var level_listens := false
var asked_enter := false  # the person pressed Enter (to say what is in the box) since the last tick
var asked_escape := false  # and Esc


var _line: LineEdit
var _shows := false  # the wizard's box was open at the last look
## What a chant does, as a spell's `parts` say it (see Spell): the first effect of this kind, or
## nothing.
static func effect_of(id: String, term: String) -> Dictionary:
	return Spell.among(RITUALS[id].get("parts", []), term)



func _ready() -> void:
	visible = false
	# Drawn above the spellbook (which is on layer 5), so the book never covers the text you're typing.
	layer = 10
	var box := PanelContainer.new()
	box.theme_type_variation = &"Chant"  # (the look is the theme's: ui/theme.tres)
	box.custom_minimum_size = Vector2(620, 0)
	# (held to the middle of the window's foot, whatever shape the window takes)
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -310.0
	box.offset_right = 310.0
	box.offset_top = -120.0
	box.offset_bottom = -120.0  # (it grows down from here to the height of what is in it)
	add_child(box)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
	_line = LineEdit.new()
	_line.custom_minimum_size = Vector2(596, 36)
	_line.placeholder_text = "incantation..."
	_line.add_theme_font_override("font", Lettering.FACE)
	_line.add_theme_font_size_override("font_size", Lettering.size_near(26))
	_line.add_theme_color_override("font_color", Color("#ffeec2"))
	_line.add_theme_color_override("font_placeholder_color", Color(0.85, 0.78, 0.62, 0.5))
	_line.text_submitted.connect(_on_submit)
	column.add_child(_line)


## The words in the box on the screen as they stand, or nothing while it is shut.
func typed() -> String:
	return _line.text if visible else ""


## Follows the wizard's box: opened when it opens, shut when it shuts (a hit, a faint, a lost voice
## or Esc shuts it from the other side).
func show_for(box: ChantBox) -> void:
	if box.open and not _shows:
		open()
	elif not box.open and _shows:
		cancel()
	_shows = box.open


## Shows the box, empty, with the cursor in it.
func open() -> void:
	_line.text = ""
	visible = true
	# Focus after the key that opened the box has finished, so that key isn't typed into it.
	_start_typing.call_deferred()


## The focus alone does not start the typing: a LineEdit given it while an arrow key is held does
## not begin to edit, and the arrows are held for turning the spellbook's pages.
func _start_typing() -> void:
	_line.grab_focus()
	_line.edit()


## Shuts the box on the screen.
func cancel() -> void:
	if visible:
		visible = false
		_line.release_focus()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		asked_escape = true
		get_viewport().set_input_as_handled()


## Enter on the words. What is said in the waiting room is heard here and is not a chant; any other
## words go to the wizard's box with the Enter key.
func _on_submit(words: String) -> void:
	if hears(words):
		return
	asked_enter = true


## The words that mean something in the waiting room: a world's name, the level, the wizard maker.
## They shut the box and say so; false when the words are none of these.
func hears(words: String) -> bool:
	if Incantation.is_world_name(words):
		_heard()
		seed_spoken.emit(words)
		return true
	if level_listens:
		var best := 0
		var best_accuracy := 0.0
		for k in LEVEL_WORDS.size():
			var here := accuracy(words, LEVEL_WORDS[k])
			if here > best_accuracy:
				best_accuracy = here
				best = k
		if best_accuracy >= BACKFIRE_BELOW:
			_heard()
			level_spoken.emit(best + 1)
			return true
	if likeness_listens and accuracy(words, LIKENESS_WORDS) >= BACKFIRE_BELOW:
		_heard()
		likeness_spoken.emit()
		return true
	return false


## What was heard is not said as a chant: the box is shut (on the screen now, in the wizard's with
## the Esc key the next tick).
func _heard() -> void:
	asked_escape = true
	cancel()


## The chant these words are, as near as they come: {id, accuracy, unfinished} (unfinished: the
## words are the start of a chant, stopped short).
static func grade(words: String) -> Dictionary:
	var best_id := ""
	var best_acc := 0.0
	var best_start := 0.0
	for id in RITUALS:
		var text: String = RITUALS[id]["text"]
		var acc := accuracy(words, text)
		var start := start_accuracy(words, text)
		if maxf(acc, start) > maxf(best_acc, best_start) or best_id == "":
			best_id = id
			best_acc = acc
			best_start = start
	return {"id": best_id, "accuracy": best_acc,
		"unfinished": best_acc < BACKFIRE_BELOW and best_start >= BACKFIRE_BELOW}


## How well the typed words match the start of a chant, as far as they go. Stopping partway through
## a chant is
## bailing out, not getting it wrong.
static func start_accuracy(typed: String, target: String) -> float:
	var a := typed.strip_edges().to_lower()
	if a.is_empty() or a.length() >= target.length():
		return 0.0
	return accuracy(a, target.substr(0, a.length()))


## Power scales from 0 at the backfire threshold to 1 at full-power accuracy.
static func power_for(acc: float) -> float:
	if acc < BACKFIRE_BELOW:
		return 0.0
	return clampf((acc - BACKFIRE_BELOW) / (FULL_POWER_AT - BACKFIRE_BELOW), 0.0, 1.0)


static func accuracy(typed: String, target: String) -> float:
	var a := typed.strip_edges().to_lower()
	var b := target.to_lower()
	if b.is_empty():
		return 0.0
	return clampf(1.0 - float(levenshtein(a, b)) / b.length(), 0.0, 1.0)


static func levenshtein(a: String, b: String) -> int:
	var prev: Array = []
	for j in range(b.length() + 1):
		prev.append(j)
	for i in range(1, a.length() + 1):
		var cur: Array = [i]
		for j in range(1, b.length() + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			cur.append(mini(mini(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost))
		prev = cur
	return prev[b.length()]
