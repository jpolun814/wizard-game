class_name SpellbookCap
extends RefCounted

## Soft-cap overload math and page sacrifice for a wizard's Ledger.
## Carrying unique spells past `Ledger.SOFT_CAP` steadily shakes the view and hand; sacrificing a
## page removes all of its copies/levels from the book.


## How many unique spells/chants count toward SOFT_CAP. Duplicate copies do not count.
## In the waiting room (`everything`), returns 0 so the player is not punished while browsing.
static func unique_count(ledger: Ledger) -> int:
	return 0 if ledger == null or ledger.everything else ledger.pages.size()


## How many unique spells are held past SOFT_CAP (0 when at or under the cap).
static func over_cap(ledger: Ledger) -> int:
	return maxi(0, unique_count(ledger) - Ledger.SOFT_CAP)


## How strongly carrying `over` unique spells past SOFT_CAP shakes the view/hand, in pixels.
static func overload_for(over: int) -> float:
	if over <= 0:
		return 0.0
	# Very minor at +1 (~0.8 px), growing steadily until +13 (20 spells, ~16 px) is hard to use.
	return clampf(0.8 * over + 0.035 * over * over, 0.0, 28.0)


## Current spellbook overload shake amplitude in pixels for this ledger.
static func overload_px(ledger: Ledger) -> float:
	return overload_for(over_cap(ledger))


## Sacrifices a page and all of its copies/levels from this book. Returns how many copies were
## removed (0 when the page is not held or in the waiting room).
static func sacrifice(ledger: Ledger, page: String) -> int:
	if ledger == null or ledger.everything or not ledger.pages.has(page):
		return 0
	var removed := int(ledger.pages[page])
	ledger.pages.erase(page)
	ledger.test_levels.erase(page)
	ledger.version += 1
	return removed
