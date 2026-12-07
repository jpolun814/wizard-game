class_name Credits
extends RefCounted

## Who made the things in the game that other people made, and the license notices the game has to
## carry. The Library shows them as a tome of its own
## (art/CREDITS.md is the long record, kept for whoever works on the game: keep the two in step). It
## follows Godot's page on complying with licenses, with the
## engine's own notices asked of the engine
## (https://docs.godotengine.org/en/stable/about/complying_with_licenses.html).

## The tome's pages of names, in order: each page is a list of [heading, lines].
const PAGES := [
	[
		["Art", [
			"ansimuz: GothicVania Cemetery, Swamp and Church (CC0)",
			"ansimuz: Underwater Fantasy (CC-BY 3.0), darkened",
			"Foxel Games: Pixel Art Book (CC0)",
			"Kenney: Particle Pack and Input Prompts (CC0)",
			"AbyssOwl: Gothic Pixel UI",
		]],
		["Fonts", [
			"Jersey 15 and Jacquard 24 by The Soft Type Project (SIL Open Font License)",
			"Olde Tome by LadyLiefy",
		]],
	],
	[
		["Music", [
			"Francesco Pirrone: Free Epic Fantasy Music Pack",
			"alkakrab: Dark Fantasy Boss Battle Tracks and Fairytale Magical Fantasy Tracks",
			"TomMusic: Free Fantasy Music Pack",
		]],
		["Code", [
			"$Q recognizer by Magrofuoco, Wobbrock, Vatavu and Anthony",
			"Made with the Godot Engine",
		]],
	],
	[
		["Sound", [
			"NOX SOUND: Essentials Series (CC0)",
			"rubberduck: CC0 sound effect packs",
			"Kenney: New Platformer Pack, Sci-fi, Interface and RPG sounds (CC0)",
			"TomMusic: Free Fantasy SFX Pack",
			"JaggedStone: Magic spell SFX (CC0)",
			"estevinho: Heartbeat sounds (CC0)",
			"rockseller: Water, splash and slime SFX (CC0)",
		]],
	],
	[
		["More sound", [
			"faxcorp: Electricity Game Sound Pack (CC0)",
			"LEGIT Audio: Fire Staff Sound Effects (CC0)",
			"christislord: Chant (CC0)",
			"Julien Matthey: Fireball (CC0)",
			"Freeze spell, from OpenGameArt (CC0)",
			"The 400 Sounds Pack, Horror SFX Free and 96 Extra SFX",
		]],
	],
]
const Q_NOTICE := "res://data/q_license.txt"
const FONT_LICENSES := ["res://fonts/OFL-Jersey15.txt", "res://fonts/OFL-Jacquard24.txt"]


## The license pages that follow the names, each long enough to be scrolled: [heading, text].
static func notices() -> Array:
	var ours := FileAccess.get_file_as_string(Q_NOTICE).strip_edges()
	for file: String in FONT_LICENSES:
		ours += "\n\n" + FileAccess.get_file_as_string(file).strip_edges()
	var engine := "Godot Engine\n\n" + Engine.get_license_text()
	# The libraries built into the engine: whose they are, then the text of each license they are
	# under.
	for part: Dictionary in Engine.get_copyright_info():
		engine += "\n%s\n" % part["name"]
		for holding: Dictionary in part["parts"]:
			for holder: String in holding["copyright"]:
				engine += "Copyright %s (%s)\n" % [holder, holding["license"]]
	var licenses: Dictionary = Engine.get_license_info()
	for license_name: String in licenses:
		engine += "\n%s\n\n%s\n" % [license_name, licenses[license_name]]
	return [["Licenses", ours], ["Engine licenses", engine]]
