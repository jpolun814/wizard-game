extends GdUnitTestSuite
## A part of the brain reads things only through what the wizard knows (BrainPicture, BrainNotice), never from the world's own lists: it could otherwise act on
## what a person could not have seen (docs/handoff/18_human_limits.md). The parts that are its senses (eyes, notice, picture, room scan) are not listed here.

const DECIDING := ["brain_attack", "brain_chant", "brain_gates", "brain_goals", "brain_ground", "brain_hand", "brain_hands", "brain_level", "brain_moves",
	"brain_places", "brain_priors", "brain_self", "brain_stamina", "brain_strokes", "brain_threat", "brain_travel", "move_do", "move_plan", "sky_goals",
	"sky_places", "wizard_brain", "brain_belief", "brain_sight", "brain_explore", "brain_danger"]
## The reads that are a look with its eyes or at what is its own, each file's by name; a new one fails until it is looked into.
const ALLOWED := {
	"brain_ground": ['"ponds"', '"lily_pads"'],        # what carries a rival, asked only of one it sees
	"wizard_brain": ['&"world"', '&"gate_source"', '"mobs"', '"vacuums"', '"darkness"'],  # the lists it reads through BrainNotice; its own skeletons and Vacuum; the dark it is in
	"brain_belief": ['"projectiles"', "SpellTargets.wizards"],  # its own shots; rivals, each asked of its eyes
	"brain_sight": ['"decoys"', "SpellTargets.wizards"],        # each asked of its eyes
	"brain_explore": ['"pages"'],                               # pages by their glow, asked of what is in view
	"brain_danger": ['"danger"'],                               # whether lava is burning it
}
const COUNTS := {  # how many lines read each of those
	'brain_belief "projectiles"': 1,
	'brain_belief SpellTargets.wizards': 1,
	'brain_danger "danger"': 1,
	'brain_explore "pages"': 1,
	'brain_ground "lily_pads"': 1,
	'brain_ground "ponds"': 1,
	'brain_sight "decoys"': 1,
	'brain_sight SpellTargets.wizards': 1,
	'wizard_brain "darkness"': 1,
	'wizard_brain "mobs"': 1,
	'wizard_brain "vacuums"': 1,
	'wizard_brain &"gate_source"': 1,
	'wizard_brain &"world"': 1,
}
const READS := ["get_nodes_in_group", "get_first_node_in_group", "Perils.all", "SpellTargets.wizards"]


func test_no_part_reads_the_worlds_lists_behind_its_eyes() -> void:
	var found := []
	var used := {}  # "file what" -> lines that read it
	for name: String in DECIDING:
		var text := FileAccess.get_file_as_string("res://scripts/brain/%s.gd" % name)
		assert_str(text).is_not_empty()
		for line: String in text.split("\n"):
			if not READS.any(func(read: String) -> bool: return line.contains(read)):
				continue
			var what: Array = ALLOWED.get(name, []).filter(func(one: String) -> bool: return line.contains(one))
			if what.is_empty():
				found.append("%s: %s" % [name, line.strip_edges()])
				continue
			var key := "%s %s" % [name, what[0]]
			used[key] = int(used.get(key, 0)) + 1
	assert_array(found).is_empty()
	assert_dict(used).is_equal(COUNTS)
