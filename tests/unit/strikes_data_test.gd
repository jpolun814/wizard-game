extends GdUnitTestSuite
## What a spell does to a body it is used against is in its data (`Spell.strikes`), and the AI works its worth out of that (`AttackModel`). A word it does not know would
## be passed over without a sound, so every word is checked against what is known.

const TERMS := ["by", "speed", "reach", "half", "after", "lasts", "every", "harm", "states", "freezes_after", "throw", "way", "pull", "shares_cost", "waits", "steps", "follows", "level",
	"sight", "kept_up", "hits_caster", "fall"]
const BY := ["shot", "lob", "roll", "spray", "ray", "front", "target", "spot", "sky", "roof", "ground", "world", "around", "creature", "body", "dash", "bait"]
const WAYS := ["away", "toward", "up", "aside"]


func test_every_word_of_what_a_spell_strikes_with_is_one_that_is_known() -> void:
	var wrong: Array[String] = []
	var said := 0
	for spell_name: String in SpellData.that_strike():
		var does: Dictionary = SpellData.SPELLS[spell_name].strikes
		said += 1
		for term: String in does:
			if not term in TERMS:
				wrong.append("%s: no such term as %s" % [spell_name, term])
		if not does.get("by", "") in BY:
			wrong.append("%s: reaches nobody in a way we know" % spell_name)
		if does.has("way") and not does["way"] in WAYS:
			wrong.append("%s: no such way as %s" % [spell_name, does["way"]])
		if does.has("throw") != does.has("way"):
			wrong.append("%s: a throw and its way go together" % spell_name)
		for state: String in does.get("states", {}):
			if not BodyStates.TABLE.has(state):
				wrong.append("%s: no such state as %s" % [spell_name, state])
		if does.has("every") and not does.has("lasts"):
			wrong.append("%s: what strikes again and again says for how long" % spell_name)
		if does.get("by", "") in ["spot", "sky", "ground", "target", "front", "around"] and not does.has("half"):
			wrong.append("%s: does not say how wide it strikes" % spell_name)
		if does.get("by", "") in ["creature", "body"] and not does.has("speed"):
			wrong.append("%s: does not say how fast it goes" % spell_name)
	assert_array(wrong).is_empty()
	assert_int(said).is_greater(40)


## The figures that stand in the scripts too: this says so if a script's figure changes and the data does not.
func test_the_figures_are_the_scripts_own() -> void:
	var same := {
		"Ignite": {"harm": Fireball.HARM, "speed": Fireball.SPEED, "throw": Fireball.KNOCK}, "Frostbolt": {"harm": IceSpear.HARM, "speed": IceSpear.SPEED},
		"Barbs": {"harm": Thorn.HARM, "speed": Thorn.SPEED}, "Pebble": {"speed": Pebble.SPEED}, "Jolt": {"harm": Jolt.HARM, "reach": Jolt.RANGE},
		"Eldritch Blast": {"harm": EldritchBlast.HARM, "reach": EldritchBlast.RANGE}, "Scythe": {"harm": Scythe.HARM, "half": Scythe.RADIUS, "throw": Scythe.KNOCK},
		"Hemorrhage": {"harm": Hemorrhage.HARM, "lasts": Hemorrhage.SECONDS, "every": Hemorrhage.TICK, "half": Hemorrhage.REACH}, "Spark": {"harm": SparkStrike.DAMAGE},
		"Firewall": {"harm": Firewall.DAMAGE, "after": Firewall.WARN, "lasts": Firewall.LIFE}, "Thunderclap": {"half": Thunderclap.RADIUS}, "Silence": {"half": Silence.RADIUS, "lasts": Silence.LIFE},
		"Shadow Step": {"harm": CasterSpells.STEP_DAMAGE}, "Geyser": {"harm": Geyser.SCALD},
		"Supernova": {"harm": Supernova.EXPLODE_DAMAGE, "half": Supernova.EXPLODE_RADIUS, "after": Supernova.RISE + Supernova.HANG},
	}
	for spell_name: String in same:
		var does: Dictionary = SpellData.SPELLS[spell_name].strikes
		for term: String in same[spell_name]:
			assert_float(float(does[term])).override_failure_message("%s says %s for %s, and its script says %s" % [spell_name, does[term], term, same[spell_name][term]]).is_equal_approx(float(same[spell_name][term]), 0.001)


func test_adrenalines_figures_are_the_wizards_own() -> void:
	var helps: Dictionary = SpellData.SPELLS["Adrenaline"].helps
	assert_float(float(helps["takes"])).is_equal_approx(Wizard.ADRENALINE_TAKEN, 0.001)
	assert_float(float(helps["deals"])).is_equal_approx(Wizard.ADRENALINE_DEALT, 0.001)


## The same for what a spell does for its caster (`Spell.helps`, read by `SelfModel` and the hands) and where its shape is drawn (`Spell.drawn`, read by `BrainHand`).
const HELPS := ["at_them", "claws", "deals", "takes", "draw", "everywhere", "finds", "follows", "haste", "hides", "hit_ends", "light", "reach", "self", "slows_near", "stays", "wall", "washes"]
const DRAWN := ["at", "off", "size", "lead", "flip", "mirror", "end", "tall", "part"]
const PLACES := ["foe", "feet", "over", "between", "self", "ground"]


func test_every_word_of_what_a_spell_helps_with_and_where_it_is_drawn_is_known() -> void:
	var wrong: Array[String] = []
	var drawn := 0
	for spell_name: String in SpellData.SPELLS:
		var spell: Spell = SpellData.SPELLS[spell_name]
		for term: String in spell.helps:
			if not term in HELPS:
				wrong.append("%s: helps has no such term as %s" % [spell_name, term])
		for term: String in spell.drawn:
			if not term in DRAWN:
				wrong.append("%s: drawn has no such term as %s" % [spell_name, term])
		if not spell.drawn.is_empty():
			drawn += 1
			if spell.drawn.has("at") and not spell.drawn["at"] in PLACES:  # (a flick is placed by its aim alone, and names no place)
				wrong.append("%s: drawn at no place we know" % spell_name)
	assert_array(wrong).is_empty()
	assert_int(drawn).is_greater(40)

