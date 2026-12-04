extends Node

## Holds the AI wizards to what a person could know. A brain may read another wizard only through what a person sees: its eyes, what was cast in view, what it
## says over its head. It may not read a rival's strength, book or health, count who is left in the match, ask whether a rival is a person, or look at the
## match's clock. It learns of obstacles and crossings only through BrainNotice, once seen. This reads the brain's scripts and fails on any line that does. (A line that must break the rule, for a reason that is written beside it,
## ends with `# knows:` and the reason.)
##
## Run from the project folder:  godot --headless --fixed-fps 60 --path . tests/checks/knowledge_check.tscn

## Each needle is something a person at the screen could not know, and why. (The first group is made up of every rival's name for itself and every private fact.)
const WHO := ["foe", "opponent", "other", "rival", "target"]
const PRIVATE := ["stamina", "max_stamina", "ledger", "is_person", "brain"]
const FORBIDDEN := {
	"get_nodes_in_group(\"wizards\")": "the whole list of wizards: a person sees only those on the screen (use Eyes and BrainSight.known)",
	"SpellTargets.wizards(": "the whole list of wizards (counting who is left tells it what no one shows a person)",
	"stage_time": "the match's clock",
	"MatchState.plan": "the match's plan",
	"MatchState.hurry": "the match's clock",
}
## Old lines that break a rule and are known: each is listed so that no new one is added; fixing one means taking it off this list.
const KNOWN := [
	"brain_belief.gd:SpellTargets.wizards",  # (it learns of each only while its eyes see them)
	"brain_sight.gd:SpellTargets.wizards",
]


## The only script that may read these.
const DOOR := {"brain_notice.gd": [".closed_gates(", ".crossings("]}
## Not the brain's own looking: eyes.gd is the eyes themselves, and room_scan.gd makes a room's list of obstacles (which the brain reads through BrainNotice).
const NOT_THE_BRAIN := ["eyes.gd", "room_scan.gd"]
## The groups each script may ask for, as "script:group".
const ASKS := [
	# held to what it can see, or its own, or what a person's screen tells them
	"brain_self.gd:snails", "brain_attack.gd:snails", "brain_explore.gd:pages", "brain_explore.gd:field_portals", "brain_travel.gd:pages", "brain_travel.gd:air_pockets",
	"brain_sight.gd:decoys", "brain_picture.gd:mobs", "brain_picture.gd:fires",
	"brain_picture.gd:rocks", "brain_picture.gd:projectiles", "brain_belief.gd:projectiles", "brain_goals.gd:pages", "brain_goals.gd:exit_points",
	"brain_places.gd:waters", "brain_ground.gd:ponds", "brain_ground.gd:lily_pads", "brain_ground.gd:danger", "wizard_brain.gd:pages", "wizard_brain.gd:mobs",
	"wizard_brain.gd:vacuums", "wizard_brain.gd:darkness", "wizard_brain.gd:world", "wizard_brain.gd:gate_source",
	# NOT yet held to what it can see: take each off this list as it is fixed, and add none
	"brain_danger.gd:danger", "brain_danger.gd:shoals", "sky_places.gd:thunderclouds", "sky_goals.gd:pages",
]


func _ready() -> void:
	var failures := 0
	var scanned := 0
	var dir := DirAccess.open("res://scripts/brain")
	var asking := RegEx.create_from_string("get_(?:first_node|nodes)_(?:in)_group\\(&?\"(\\w+)\"")
	for file in dir.get_files():
		if not file.ends_with(".gd"):
			continue
		scanned += 1
		var lines := FileAccess.get_file_as_string("res://scripts/brain/" + file).split("\n")
		for i in lines.size():
			var line: String = lines[i]
			var code := line.get_slice("#", 0) if not line.contains("# knows:") else ""
			if not NOT_THE_BRAIN.has(file):
				for found: RegExMatch in asking.search_all(code):
					if not ASKS.has(file + ":" + found.get_string(1)):
						failures += 1
						print("FAIL %s:%d  asks the game for \"%s\": can a person see that? -- %s" % [file, i + 1, found.get_string(1), line.strip_edges()])
			for needle: String in [".closed_gates(", ".crossings("]:
				if code.contains(needle) and not DOOR.get(file, []).has(needle) and not NOT_THE_BRAIN.has(file) and not code.contains("notice" + needle):
					failures += 1
					print("FAIL %s:%d  obstacles are learned of only by seeing them (BrainNotice) -- %s" % [file, i + 1, line.strip_edges()])
			var needles := FORBIDDEN.duplicate()
			for who: String in WHO:
				for fact: String in PRIVATE:
					needles[who + "." + fact] = "a rival's strength, book or kind is not seen"
			for needle: String in needles:
				var at := code.find(needle)
				if at < 0:
					continue
				if at > 0 and (code[at - 1] == "_" or code[at - 1] == "." or code[at - 1].to_lower() != code[at - 1].to_upper()):
					continue  # (the end of a longer name, or something's own)
				var listed := false
				for known: String in KNOWN:
					if known.begins_with(file + ":") and code.contains(known.get_slice(":", 1)):
						listed = true
				if not listed:
					failures += 1
					print("FAIL %s:%d  %s -- %s" % [file, i + 1, needles[needle], line.strip_edges()])
	print("%d brain lines break what a person could know" % failures if failures > 0 else "ok knowledge_check (%d scripts read)" % scanned)
	get_tree().quit(1 if failures > 0 else 0)
