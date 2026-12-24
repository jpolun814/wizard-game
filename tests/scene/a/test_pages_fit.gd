extends GutTest

## Every page of the spellbook and of the library's tomes holds all that is written on it (#311):
## nothing is pushed off the foot, or past the side.

## A page has the most to hold at a high level (the mark, longer figures) and not yet cast ("NEW!").
const LEVEL := 10
const TOMES := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood", "chants"]


## A library that knows every page, so none is left blank.
class Known extends LibraryScreen:
	func _known(_page: String) -> bool:
		return true


## How far what is in `column` reaches past the page it is on, as words, or "" if it all fits.
func _over(column: Control, page: String) -> String:
	var over := column.get_combined_minimum_size() - (column.get_parent() as Control).size
	return "%s by %s" % [page, over] if over.x > 0.0 or over.y > 0.0 else ""


func test_every_page_of_the_spellbook_fits() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(2)
	var ledger := Ledger.of(Pages.every())
	lab.player.ledger = ledger
	var book := Spellbook.new()
	lab.add_child(book)
	await wait_process_frames(2)
	book.show_page("contents")
	await wait_seconds(0.4)  # the book falls open: writing that is hidden is not laid out
	var bad := {}
	for page: String in SpellData.spells:
		ledger.test_levels[page] = LEVEL
	var names: Array = book._page_of.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return book._page_of[a] < book._page_of[b])
	for at in range(0, names.size(), 2):  # a spread holds two
		book.show_page(names[at])
		await wait_process_frames(3)
		for page: String in names.slice(at, at + 2):
			var said := _over([book._left, book._right][book._page_of[page] % 2], page)
			if said != "":
				bad[said] = true
	assert_eq(bad.keys(), [])
	TestStage.close(lab)


func test_every_page_of_the_tomes_fits() -> void:
	var library := Known.new()
	add_child_autofree(library)
	var bad := []
	for tome: String in TOMES:
		library.open_tome(tome)
		await wait_seconds(0.4)
		var pages := library._pages_of(tome)
		for spread in ceili(pages.size() / 2.0):
			library._spread = spread
			library._show_spread()
			await wait_process_frames(3)
			for side in 2:
				for child in library._areas[side].get_children():
					if child is VBoxContainer and not child.is_queued_for_deletion():
						var said := _over(child, pages[spread * 2 + side])
						if said != "":
							bad.append(said)
	assert_eq(bad, [])
