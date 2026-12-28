extends GutTest

## Audits what SpellLimits.refusal reports for every spell while flying vs on the ground, so moving
## the lists into spell data cannot change a word shown to a player (#403).

const EXPECTED_FLYING := {
	"Berry Bush": "No ground",
	"Bloodhound": "No ground",
	"Bramble": "No ground",
	"Earthquake": "No ground",
	"Featherfall": "No need",
	"Flaming Sphere": "No ground",
	"Flytrap": "No ground",
	"Frost Bridge": "No ground",
	"Geyser": "No ground",
	"Glowcap": "No ground",
	"Healing Spring": "No ground",
	"Liana": "No ground",
	"Lily Pads": "No ground",
	"Moonbeam": "No ground",
	"Mudslide": "No ground",
	"Raise Dead": "No ground",
	"Rocket Jump": "No need",
	"Sinkhole": "No ground",
	"Stalagmite": "No ground",
	"Stone Wall": "No ground",
	"Tide Surf": "No ground",
	"Updraft": "No need",
}


func test_spell_limits_refusal_matches_every_spell() -> void:
	var wizard := Wizard.new()
	wizard.flying = true
	var wrong: Array[String] = []
	for spell_name: String in SpellData.spells:
		if spell_name in ["Wild Shape", "Golem", "Lodestone"]:
			continue
		var expected: String = EXPECTED_FLYING.get(spell_name, "")
		var got := SpellLimits.refusal(wizard, spell_name)
		if got != expected:
			wrong.append("%s (flying): expected '%s', got '%s'" % [spell_name, expected, got])
	wizard.flying = false
	for spell_name: String in SpellData.spells:
		if spell_name in ["Wild Shape", "Golem", "Lodestone"]:
			continue
		var got := SpellLimits.refusal(wizard, spell_name)
		if got != "":
			wrong.append("%s (ground): expected '', got '%s'" % [spell_name, got])
	wizard.queue_free()
	assert_eq(wrong, [] as Array[String])


func test_spell_requires_entries() -> void:
	var expected := {
		"Lodestone": "no_lodestone",
		"Icicles": "ceiling",
		"Oil Slick": "ground_under",
		"Faint": "blood_target",
		"Leech": "leech_target",
		"Bloodhound": "hound_target",
		"Slam": "slam_sight",
		"Voodoo Doll": "doll_target",
	}
	var wrong: Array[String] = []
	for spell_name: String in SpellData.spells:
		var got: String = SpellData.spells[spell_name].requires
		var want: String = expected.get(spell_name, "")
		if got != want:
			wrong.append("%s: expected '%s', got '%s'" % [spell_name, want, got])
	assert_eq(wrong, [] as Array[String])
