extends GutTest

## One reading of a pile of pages is one save of the Library, with every page in it.

const PATH := "user://test_library_reading.json"

var _lab: Lab


func before_each() -> void:
	Library.open(PATH)
	DirAccess.remove_absolute(PATH)
	_lab = TestStage.open(self)


func after_each() -> void:
	TestStage.close(_lab)
	Library.open()
	DirAccess.remove_absolute(PATH)


func test_one_reading_saves_once_and_holds_every_page() -> void:
	var spoils: Array[String] = []
	spoils.assign(SpellData.spells.keys().slice(0, 30))
	var pickup := PagePickup.new()
	pickup.spoils = spoils
	pickup.page = spoils[0]
	_lab.add_child(pickup)
	_lab.player.add_to_group("player")
	_lab.player.ledger = Ledger.new()
	var before := Library.saves
	pickup.take(_lab.player.ledger)
	assert_eq(Library.saves - before, 1, "one reading, one save")
	Library.open(PATH)  # (read back from the file, as a game started afresh would)
	for page: String in spoils:
		assert_eq(int(Library.stats()["pages"].get(page, 0)), 1, page)


func test_a_reading_of_copies_saves_nothing() -> void:
	var pickup := PagePickup.new()
	pickup.page = SpellData.spells.keys()[0]
	_lab.add_child(pickup)
	_lab.player.add_to_group("player")
	_lab.player.ledger = Ledger.of([pickup.page])
	var before := Library.saves
	pickup.take(_lab.player.ledger)
	assert_eq(Library.saves - before, 0)
