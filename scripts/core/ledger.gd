class_name Ledger
extends RefCounted

## What one wizard has in their spellbook: the pages they hold. A spell or chant can only be cast
## once its page is here. In the waiting
## room the ledger is everything: every page is known. A page is a spell's name, or "chant:" and a
## chant's id (the Mark and the Return
## share one page, the Mark's).

## The chants that are said once: the gift stays, through every world of the match.
const LASTING := ["minimap", "insight", "double_jump", "haste", "darkvision"]


## How many levels a familiar adds to each known spell of its school (33_familiars.md: +3).
const FAMILIAR_LEVELS := 3

## How many unique spells a wizard can hold before the book begins to shake their view and hand.
## Duplicate copies/levels do not count; chants and the starting heal do.
const SOFT_CAP := 12

## Flat max stamina restored when sacrificing a spell (and all of its copies) from the book.
const SACRIFICE_HEAL := 10.0

var everything := false  # the waiting room: no page is missing
# the school (Fire, Water, Air, Earth, Flora, Shadow, Blood) of the familiar this wizard bonded
# with, or "" for none. Read by level(); set through set_familiar, which tells the AI's caches.
var familiar := ""
var pages := {}          # page -> how many copies are held (an int; 1 for a page held once)
# bumped on every change to the book, including a second copy of a page that is already held (the
# count of pages does not change then, so the AI's caches watch this instead)
var version := 0
# page -> level, set by the F1 debug panel only (see set_test_level); never set in a real match
var test_levels := {}
# page -> true, for the spells and chants this wizard has cast or said this game (the book marks the
# ones that are still new)
var cast := {}
# chant id -> true, for the chants that, once said, hold for the rest of the match (see
# Ledger.LASTING)
var settled := {}
# a second chance waits on this wizard (the chant of that name): kept here so it goes with them from
# world to world, until it is used
var armed := false

## A ledger that holds every page, for the waiting room.
static func complete() -> Ledger:
	var ledger := Ledger.new()
	ledger.everything = true
	return ledger


## A ledger that holds only these pages.
static func of(starters: Array) -> Ledger:
	var ledger := Ledger.new()
	for page in starters:
		ledger.pages[page] = 1
	return ledger


func knows(page: String) -> bool:
	return everything or pages.has(page)


## A spell, by its name.
func knows_spell(spell: String) -> bool:
	return knows(spell)


## A chant, by its id.
func knows_chant(ritual_id: String) -> bool:
	return knows("chant:" + ritual_id)


## A chant of the LASTING kind has been said: its gift stays from now on.
func settle(ritual_id: String) -> void:
	if LASTING.has(ritual_id):
		settled[ritual_id] = true


func is_settled(ritual_id: String) -> bool:
	return settled.has(ritual_id)


## A spell has been cast, or a chant said (a chant by its page, "chant:" and its id).
func mark_cast(page: String) -> void:
	cast[page] = true


func has_cast(page: String) -> bool:
	return cast.has(page)


## One more copy of a page. A second copy raises the spell's level (level = copies).
func learn(page: String) -> void:
	pages[page] = int(pages.get(page, 0)) + 1
	version += 1


func learn_all() -> void:
	for page in Pages.every():
		pages[page] = 1
	version += 1


## How many copies of a page are held: the real count, or 1 for the waiting room, where every page
## is held once. It never reads test_levels (that is for the F1 panel only, see level).
func copies(page: String) -> int:
	if everything:
		return 1
	return int(pages.get(page, 0))


## A spell's level: 0 when the page is not known, and otherwise its copies (at least 1), plus
## FAMILIAR_LEVELS for a spell of the familiar's school. A page the F1 panel set (test_levels) gives
## that level instead, but only a page the ledger already knows.
func level(page: String) -> int:
	if not knows(page):
		return 0
	if test_levels.has(page):
		return int(test_levels[page])
	var base := maxi(1, copies(page))
	if is_familiar_spell(page):
		base += FAMILIAR_LEVELS
	return base


## Whether a page is a spell of the school this wizard's familiar belongs to. Chants have no school
## here, so they never get the bonus.
func is_familiar_spell(page: String) -> bool:
	if familiar == "" or not SpellData.spells.has(page):
		return false
	return SpellData.spells[page].school == familiar


## Bonds this wizard with a familiar of a school ("" sends it away). The AI's caches watch
## `version`,
## so they must hear about it.
func set_familiar(school: String) -> void:
	familiar = school
	version += 1


## For the F1 debug panel: sets a page's level directly, and tells the AI's caches the book changed.
func set_test_level(page: String, value: int) -> void:
	test_levels[page] = value
	version += 1


## How many pages are held.
func count() -> int:
	return Pages.every().size() if everything else pages.size()


## How many unique spells/chants count toward SOFT_CAP. Duplicate copies do not count.
## In the waiting room (`everything`), returns 0 so the player is not punished while browsing.
func unique_count() -> int:
	return 0 if everything else pages.size()


## How many unique spells are held past SOFT_CAP (0 when at or under the cap).
func over_cap() -> int:
	return maxi(0, unique_count() - SOFT_CAP)


## How strongly carrying `over` unique spells past SOFT_CAP shakes the view/hand, in pixels.
static func overload_for(over: int) -> float:
	if over <= 0:
		return 0.0
	# Very minor at +1 (~0.8 px), growing steadily until +13 (20 spells, ~16 px) is hard to use.
	return clampf(0.8 * over + 0.035 * over * over, 0.0, 28.0)


## Current spellbook overload shake amplitude in pixels for this ledger.
func overload_px() -> float:
	return overload_for(over_cap())


## Sacrifices a page and all of its copies/levels from this book. Returns how many copies were
## removed (0 when the page is not held or in the waiting room).
func sacrifice(page: String) -> int:
	if everything or not pages.has(page):
		return 0
	var removed := int(pages[page])
	pages.erase(page)
	test_levels.erase(page)
	version += 1
	return removed
