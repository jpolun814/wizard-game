class_name BrainSacrifice
extends RefCounted

## Lets an AI wizard decide whether to sacrifice a page from its spellbook using the same shared
## picture and worth scoring as the rest of the brain (`BrainWorth`).
##
## A sacrifice is chosen when its benefit—shedding overload wobble (`SpellbookCap.overload_for`)
## plus the +10 max stamina heal (capped by missing max stamina)—beats the worth of the weakest
## held page. Already-settled lasting chants keep their gift after leaving the book, so sacrificing
## one costs nothing.

static func consider(brain: WizardBrain) -> void:
	var wizard := brain.wizard
	if wizard == null or wizard.dead or wizard.ledger == null or wizard.ledger.everything:
		return
	var over := SpellbookCap.over_cap(wizard.ledger)
	if over <= 0:
		return
	var arena := wizard.get_parent() as Arena
	if arena == null:
		return
	if Net.online() and not Net.is_host():
		return
	# What sacrificing any single page gains: overload relief plus usable healing.
	var wobble_relief := SpellbookCap.overload_for(over) - SpellbookCap.overload_for(over - 1)
	var missing := maxf(0.0, Wizard.MAX_STAMINA - wizard.max_stamina)
	var heal_gain := minf(Ledger.SACRIFICE_HEAL, missing)
	var best_page := ""
	var best_margin := 0.0
	for page: String in wizard.ledger.pages.keys():
		var loss := _page_loss(brain, page)
		# Each pixel of overload wobble relief outweighs keeping a redundant or weak spell once
		# the book grows past the cap.
		var gain := heal_gain + wobble_relief * float(over)
		var margin := gain - loss
		if margin > best_margin:
			best_margin = margin
			best_page = page
	if best_page != "":
		arena.sacrifice_page(wizard, best_page)


static func _page_loss(brain: WizardBrain, page: String) -> float:
	var ledger := brain.wizard.ledger
	if page.begins_with("chant:"):
		var id := page.trim_prefix("chant:")
		if ledger.is_settled(id):
			return 0.0
		# Keep non-settled utility chants (like Rift/healing) above weak duplicate-role spells.
		return 18.0
	if not SpellData.spells.has(page):
		return 18.0
	var s: Spell = SpellData.spells[page]
	if s.heals():
		return 24.0
	return maxf(0.0, brain.goals.worth.spell_worth(page, ledger.level(page)))
