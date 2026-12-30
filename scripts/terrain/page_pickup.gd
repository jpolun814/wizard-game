class_name PagePickup
extends Node2D

## A page of the spellbook that floats and bobs a little above the floor, outlined in the glow of
## its school. Touching it and pressing Tab reads it into the spellbook, and the page is gone.
## A page the book already has is read too: it is one more copy, which raises that spell's level
## (level = copies), and a line floats up over the reader. A pile (`spoils`) holds every copy a
## dead wizard had. Its origin is the floor beneath it.

## How far the outer halo of a page reaches (px): its light is seen from the edge of the
## screen when it lies this far past it (an AI wizard looks no farther).
## Emitted when a wizard reads this pickup (`reader_id` is the wizard's instance id, or 0).
signal picked_up(wizard_id: int)

const GLOW_REACH := 150.0
# How high its middle floats over the floor: low enough that a standing wizard's head meets every
# kind of it (the jungle's floor is mud from end to end, and nobody jumps out of mud).
const FLOAT := 78.0
# the same page in a breeze: a strip of FLUTTER_FRAMES frames (`tools/prepare_page_frames.py`)
const FLUTTER := preload("res://art/props/page_flutter.png")
const FLUTTER_FRAMES := 16
const FLUTTER_RATE := 10.0  # frames a second
# the same strip, barely stirring: the pages of a fan, which lie in a hand and only rustle
const RUSTLE := preload("res://art/props/page_rustle.png")
# a page turning over as it flies: TUMBLE_FRAMES frames
const TUMBLE := preload("res://art/props/page_tumble.png")
const TUMBLE_FRAMES := 12
# the whole book, closed: what a fallen wizard leaves
const BOOK := preload("res://art/props/spellbook.png")
const OUTLINE := preload("res://scripts/terrain/page_outline.gdshader")
const CHANT_COLOR := Color("#ffe9a0")
# a page held in a hound's mouth, drawn at its size (tools/make_prop_art.py)
const CARRIED := preload("res://art/props/page_carried.png")
# the look of a sealed page: no school shows on it, so a page cannot be told by its color
const PARCHMENT := Color("#f2e2b0")
const CHIME_NEAR := 500.0  # a page chimes once when the wizard comes this close
const CHIME_FAR := 720.0   # and again only after they have gone this far from it

var page := ""
# A sealed page does not say which page it is until someone reads it (owner, 2026-12-13: a
# familiar's school can lean the draw). "" is a fixed page, as before; otherwise "open" (one page
# from the world's bag), "copy" and "stack" (one spell, a stack being
# `count` copies of it) or "start" (one wizard's starting pile). WorldPages.draw makes the draw.
var sealed := ""
# how many pages a sealed pickup holds before it is read (a stack: 3; a starting pile: its four, the
# light page if dark, and the chants). Not used for a fixed page.
var count := 1


# a dead wizard's whole book, lying together: reading it reads every page in it, and `page` is the
# first of them
var spoils: Array[String] = []
# the words "Press Tab to read" show from afar, not only to one touching it (the tutorial's
# first pages)
var always_hint := false
# the pages in `spoils` lie fanned out like cards, not shut in a book: one read takes them all
var fan := false
var _t := 0.0
var _sprite: Sprite2D
var _hint: Label
var _color := CHANT_COLOR  # the outline
var _glow := CHANT_COLOR   # the light, in the school's own color
var _chimed := false
var _cards: Array[Sprite2D] = []  # the pages of a fan
var _marks: Array[Node2D] = []    # the "?" or gesture overlays drawn over the page art
var _carried := false  # held in a mouth: small, still and unlit (see set_carried)
var _on_screen := true
var _lying: Texture2D  # what it looked like before it was taken up
# its hitbox: the size of its picture, where the picture rests (it bobs and rocks a few pixels about
# that, by the dice of what is only seen, so the hitbox does not follow)
var _hitbox: DrawnBox


## True when reading this pickup draws its pages from the world's bags (a sealed page). A Mirage
## looks
## sealed but draws nothing: it fades on being read (see Mirage).
func drawn_on_read() -> bool:
	return sealed != "" and not self is Mirage


func _ready() -> void:
	add_to_group("pages")
	z_index = 3
	if sealed != "":
		_glow = PARCHMENT
		_color = PARCHMENT.lightened(0.1)
	elif SpellData.spells.has(page) and (spoils.is_empty() or fan):
		_glow = SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
		_color = _glow.lightened(0.2)
	_t = Dice.looks.randf() * TAU
	_sprite = Sprite2D.new()
	if not spoils.is_empty() and not fan:
		_sprite.texture = BOOK
	else:
		_set_flutter(_sprite)
	_sprite.material = _outlined(_color)
	add_child(_sprite)
	if fan:
		_fan_out()
	_attach_marks()
	_make_hitbox(_picture())
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 20 if always_hint else 14)
	_hint.add_theme_color_override("font_color", Color("#ffe9a0"))
	_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.position = Vector2(-90.0, -FLOAT - 70.0)
	_hint.size = Vector2(180.0, 20.0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false
	add_child(_hint)
	material = Fx.additive()  # the halo below adds light to what is behind it
	PagePickup.glow_of(self, _glow, FLOAT)
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(-96.0, -FLOAT - 96.0, 192.0, 192.0)
	notifier.screen_entered.connect(_set_on_screen.bind(true))
	notifier.screen_exited.connect(_set_on_screen.bind(false))
	add_child(notifier)
	_set_on_screen(false)


func _set_on_screen(shown: bool) -> void:
	_on_screen = shown
	set_physics_process(shown or _carried or self is FallingPage)
	var light := get_node_or_null("GlowLight") as PointLight2D
	if light != null:
		light.enabled = shown
	var sparks := get_node_or_null("GlowSparks") as CPUParticles2D
	if sparks != null:
		sparks.emitting = shown
		sparks.visible = shown


## The box of its picture where it rests: of the page, of the book, or round every card of a fan.
func _picture() -> Rect2:
	var out := Drawn.solid_box(_sprite.texture, _sprite.hframes) if _cards.is_empty() else Rect2()
	for k in _cards.size():
		var card := _cards[k].transform * Drawn.solid_box(RUSTLE, FLUTTER_FRAMES)
		out = card if k == 0 else out.merge(card)
	return Rect2(out.position + Vector2(0.0, -FLOAT), out.size)


## Gives it the hitbox of a picture, laid from its origin.
func _make_hitbox(picture: Rect2) -> void:
	if _hitbox != null:
		_hitbox.free()
	_hitbox = DrawnBox.of(picture)
	add_child(_hitbox)


## The light a page or a familiar's bell gives off, and the motes of its color that drift up off
## it. Shared by both (33b step
## 4); a bell asks for less `energy`, so its school's color does not burn to white.
static func glow_of(owner_node: Node2D, glow: Color, height: float, energy := 0.9) -> void:
	var light := PointLight2D.new()  # and lights the dark round it, in the school's color
	light.name = "GlowLight"
	light.texture = Fx.glow("light_01")
	light.texture_scale = 420.0 / Fx.TEX_SIZE
	light.color = glow
	light.energy = energy
	light.position = Vector2(0, -height)
	owner_node.add_child(light)
	# motes of its color drifting up off it
	var sparks := Fx.trail(glow, 14, 1.4, 25.0, Vector2(0, -18), "star_04", 9.0)
	sparks.name = "GlowSparks"
	sparks.local_coords = true
	sparks.position = Vector2(0, -height)
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 22.0
	sparks.material = Fx.additive()
	owner_node.add_child(sparks)
	sparks.emitting = true


## A material that outlines a page in a color.
func _outlined(color: Color) -> ShaderMaterial:
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("outline_color", color)
	return outline


## How far the card at this place in the hand leans, in radians, left to right.
func _lean_of(index: int) -> float:
	return (float(index) - float(_card_count() - 1) * 0.5) * 0.17


## How many cards a fan shows: its spoils, or for a sealed pile the pages it holds before the draw.
func _card_count() -> int:
	return count if sealed != "" else spoils.size()


## The pages of a fan lie spread like a hand of cards, each leaning a little more than the one
## before and outlined in the color of its own school.
## `_sprite` is only the holder that bobs and sways, with the cards hanging from it.
func _fan_out() -> void:
	_sprite.texture = null
	for k in _card_count():
		var lean := _lean_of(k)
		var card := Sprite2D.new()
		card.texture = RUSTLE
		card.hframes = FLUTTER_FRAMES
		card.rotation = lean
		# the outer cards sit a little lower, as a hand of cards does
		card.position = Vector2(lean * 70.0, lean * lean * 60.0)
		card.z_index = k  # later cards over earlier ones
		var school_color: Color = (SpellData.SCHOOL_COLORS[SpellData.spells[spoils[k]].school]
			if sealed == "" and SpellData.spells.has(spoils[k]) else PARCHMENT)
		card.material = _outlined(school_color.lightened(0.2))
		_sprite.add_child(card)
		_cards.append(card)


## Gives a sprite the fluttering page, a strip of frames it steps through.
static func _set_flutter(sprite: Sprite2D) -> void:
	sprite.texture = FLUTTER
	sprite.hframes = FLUTTER_FRAMES


func _physics_process(delta: float) -> void:
	if not _on_screen and not _carried:
		return
	_t += delta
	if _sprite.texture == FLUTTER:
		_sprite.frame = int(_t * FLUTTER_RATE) % FLUTTER_FRAMES
	for card in _cards:
		# (no two cards stir together)
		card.frame = (int(_t * FLUTTER_RATE) + card.z_index * 5) % FLUTTER_FRAMES
	_sprite.position = Vector2(0.0, -FLOAT + (0.0 if _carried else sin(_t * 2.0) * 6.0))
	_sprite.rotation = 0.0 if _carried else sin(_t * 1.3) * 0.06
	var strength := 0.0 if _carried else 0.75 + 0.25 * sin(_t * 3.0)
	if _cards.is_empty():
		(_sprite.material as ShaderMaterial).set_shader_parameter("strength", strength)
	else:
		for card in _cards:
			(card.material as ShaderMaterial).set_shader_parameter("strength", strength)
	_chime()
	var wizard := get_tree().get_first_node_in_group("player") as Node2D
	var show_hint := is_underfoot() or (always_hint and (wizard == null or gives(wizard.ledger)))
	if _hint.visible != show_hint:
		_hint.visible = show_hint
	if show_hint:
		var want_text := ("Press Tab to read" if wizard == null or gives(wizard.ledger)
			else "Press Tab to read it again")
		if _hint.text != want_text:
			_hint.text = want_text
	queue_redraw()


## A soft chime as the wizard comes near, so a page is not walked past unheard.
func _chime() -> void:
	var wizard := get_tree().get_first_node_in_group("player") as Node2D
	# a sealed page does not say what it is, so it always chimes: a known page never gives itself away
	if wizard == null or wizard.dead or (sealed == "" and wizard.ledger.knows(page)):
		return
	var far := SpellTargets.center_of(wizard).distance_to(global_position + Vector2(0, -FLOAT))
	if not _chimed and far < CHIME_NEAR:
		_chimed = true
		Sfx.cue("page_pickup", "rustle", global_position + Vector2(0, -FLOAT), -12.0)
	elif _chimed and far > CHIME_FAR:
		_chimed = false


## True while the player's wizard touches the page.
func is_underfoot() -> bool:
	var wizard := get_tree().get_first_node_in_group("player") as Node2D
	return wizard != null and not wizard.dead and is_under(wizard)


## True while this wizard's hitbox touches the page: what it takes to read it.
func is_under(wizard: Node2D) -> bool:
	return touches(Touching.of(wizard))


## The same for a hitbox already taken, asked of many pages.
func touches(hitbox: Touching) -> bool:
	return _hitbox.touched_by(hitbox)


## The schools its pages are outlined in, which anyone who looks at it sees (a chant is
## outlined in no school's color, and is left out).
func schools() -> Array[String]:
	if sealed != "":
		return []  # a sealed page is parchment, in no school's color
	return PagePickup.schools_of(page, spoils)




## The same for any page or book (what `SeenPage` remembers).
static func schools_of(first: String, book: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for each: String in (book if not book.is_empty() else [first]):
		if SpellData.spells.has(each) and not out.has(SpellData.spells[each].school):
			out.append(SpellData.spells[each].school)
	return out


## The pages here that a ledger does not hold yet.
func new_pages(ledger: Ledger) -> Array[String]:
	if sealed != "":
		return []  # not known until it is read: the names come with the read (see `take`)
	return PagePickup.new_in(ledger, page, spoils)


## The same for any page or book (what `SeenPage` remembers). Each name is listed once, however many
## copies lie there: the AI and the pile's cards count pages, not copies.
static func new_in(ledger: Ledger, first: String, book: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for each: String in (book if not book.is_empty() else [first]):
		if not ledger.knows(each) and not out.has(each):
			out.append(each)
	return out


## Every page read from this pickup, one name per copy (`spoils` when it is a pile, else its page).
func pages_here() -> Array[String]:
	var out: Array[String] = []
	if sealed != "":
		return out  # what it holds is drawn when it is read (see WorldPages.draw)
	if spoils.is_empty():
		out.append(page)
	else:
		out.assign(spoils)
	return out


## What an AI wizard that has set eyes on this page keeps of it (`BrainNotice`,
## `Sighting`): all a person sees of a page, which does not change once it lies there.
func sight_facts() -> Dictionary:
	return {"page": page, "spoils": spoils, "mirage": self is Mirage, "sealed": sealed,
		"count": count}.merged(_hitbox.facts())


## True when there is something here for the ledger to read: any page, new or already held, since a
## copy of a known page raises its level. The waiting room holds every page, so it reads nothing.
func gives(ledger: Ledger) -> bool:
	return not ledger.everything and (sealed != "" or not pages_here().is_empty())


## The spells a page or book holds that are spells (each of a book's, or the one page's).
func spells_on() -> Array[String]:
	return spells_of(page, spoils)


static func spells_of(first: String, book: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for each: String in (book if not book.is_empty() else [first]):
		if SpellData.spells.has(each):
			out.append(each)
	return out


## Reads every page here into a wizard's ledger (each copy counts) and takes them off the ground.
## Returns the first page that was new, or this one's first page when all were held already. A spell
## whose level rose floats its name and new level up over the reader; a spell read for the first
## time gets no line.
## `names` are the pages read, one name per copy, as the host drew them. A sealed page has none of
## its
## own, so it must be given them; a fixed page reads its own when none are given.
func take(ledger: Ledger, names: Array = []) -> String:
	var here: Array[String] = []
	if names.is_empty():
		here = pages_here()
	else:
		here.assign(names)
	var fresh: Array[String] = []
	for each in here:
		if not ledger.knows(each) and not fresh.has(each):
			fresh.append(each)
	var before := {}  # page -> its level before this read
	for each in here:
		before[each] = ledger.level(each)
	var reader := get_tree().get_first_node_in_group("player") as Wizard
	var reader_body: Wizard = null  # the wizard whose book this is, on this machine
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		if is_instance_valid(w) and w.ledger == ledger:
			reader_body = w
	var reader_id := reader_body.get_instance_id() if reader_body != null else 0
	for each in here:
		ledger.learn(each)
		MatchRecorder.event(self, "page",
			{"id": reader_id, "page": each, "x": int(global_position.x), "y": int(global_position.y)})
	if reader != null and reader.ledger == ledger:
		# pages the person at this machine found, all at once: the Library is written whole
		Library.record_pages(fresh,
			(get_parent() as Arena).state.current_biome() if get_parent() is Arena else "")
	if reader_body != null:
		var line := 0
		var shown := {}  # spells already given a line: a pile of copies gets one line each
		for each in here:
			if before[each] == 0 or not SpellData.spells.has(each) or shown.has(each):
				continue
			shown[each] = true
			var at := reader_body.global_position + Vector2(0, -90.0 - 18.0 * line)
			var color: Color = SpellData.SCHOOL_COLORS[SpellData.spells[each].school]
			FloatText.spawn(get_parent(), at, "%s %d" % [each, ledger.level(each)], color)
			line += 1
	Fx.burst(get_parent(), global_position + Vector2(0, -FLOAT), _color, 14, 130.0, 0.5, true)
	if reader_body != null:
		ArcaneFx.burst_sparks(get_parent(), reader_body.center(), _color, 10, 56.0, 0.55, 4.6,
			-22.0, 8)
	picked_up.emit(reader_id)
	queue_free()
	# (a sealed pickup whose bag ran out holds nothing to give: it is taken all the same, and says so
	# as "")
	if not fresh.is_empty():
		return fresh[0]
	return here[0] if not here.is_empty() else ""


## The page the wizard stands under, or null. Where several lie within reach (a dropped book beside
## a page, a fan beside another) the one that gives them
## something comes first, a page that is really there before a mirage, so a page already read never
## stands between the wizard and a new one.
static func underfoot(tree: SceneTree) -> PagePickup:
	return under(tree, tree.get_first_node_in_group("player") as Wizard)


## The page this wizard would read, standing where it is: one that is new to its book before one it
## has, and a real page before a mirage. Nothing when it is dead.
static func under(tree: SceneTree, wizard: Wizard) -> PagePickup:
	var best: PagePickup = null
	var best_rank := -1
	if wizard == null or wizard.dead:
		return null
	var hitbox := Touching.of(wizard)
	for pickup: PagePickup in tree.get_nodes_in_group("pages"):
		if pickup.is_queued_for_deletion() or not pickup.touches(hitbox):
			continue
		var rank := 0
		if wizard != null and pickup.gives(wizard.ledger):
			rank = 1 if pickup is Mirage else 2
		if rank > best_rank:
			best = pickup
			best_rank = rank
	return best


## Taken up in a creature's mouth, it is a small page with no light of its own; put down, it is as
## it was. Its origin stays FLOAT under where it is seen.
func set_carried(held: bool) -> void:
	if held == _carried:
		return
	_carried = held
	if held:
		_lying = _sprite.texture
	_sprite.texture = CARRIED if held else _lying
	_sprite.hframes = FLUTTER_FRAMES if _sprite.texture == FLUTTER else 1
	_sprite.frame = 0
	for card in _cards:
		card.visible = not held
	for mark in _marks:
		mark.visible = not held
	_make_hitbox(Rect2(Drawn.solid_box(CARRIED).position + Vector2(0.0, -FLOAT),
		Drawn.solid_box(CARRIED).size) if held else _picture())
	for child in get_children():
		if child is PointLight2D or child is CPUParticles2D:
			child.visible = not held
	queue_redraw()


func _draw() -> void:
	if _carried:
		return
	# the light seen from afar
	Fx.draw_glow(self, Vector2(0, -FLOAT), GLOW_REACH + sin(_t * 2.0) * 10.0,
		Color(_glow.r, _glow.g, _glow.b, 0.22))
	Fx.draw_glow(self, Vector2(0, -FLOAT), 70.0 + sin(_t * 2.6) * 6.0,
		Color(_glow.r, _glow.g, _glow.b, 0.3))
	Fx.draw_glow(self, Vector2(0, -FLOAT), 34.0 + sin(_t * 3.0) * 3.0,
		Color(_glow.r, _glow.g, _glow.b, 0.5))


## Draws the face mark on a fluttering page (or each card of a fan): a black "?" on sealed pages
## (including Mirage), the gesture in the school's color on revealed drawn spells, and nothing extra
## on chants (they keep the existing text-line look).
func _attach_marks() -> void:
	if self is FamiliarBell or (not spoils.is_empty() and not fan):
		return
	if not _cards.is_empty():
		for k in _cards.size():
			var card_page := spoils[k] if sealed == "" and k < spoils.size() else page
			var mark := _make_mark(card_page)
			if mark != null:
				mark.z_index = 1
				_cards[k].add_child(mark)
				_marks.append(mark)
	else:
		var mark := _make_mark(page)
		if mark != null:
			mark.z_index = 1
			_sprite.add_child(mark)
			_marks.append(mark)


func _make_mark(for_page: String) -> Node2D:
	if sealed != "":
		return PageMark.mystery()
	if SpellData.spells.has(for_page):
		var s: Spell = SpellData.spells[for_page]
		var color: Color = SpellData.SCHOOL_COLORS.get(s.school, Color.BLACK)
		if color.get_luminance() > 0.7:
			color = color.darkened(0.35)
		return PageMark.gesture(GestureTemplates.preview_points(s.gesture), color)
	return null


## A small non-additive overlay drawn on top of a page sprite so ink and gestures read on parchment.
class PageMark extends Node2D:
	const INK := Color(0.08, 0.05, 0.06, 0.92)
	const BOX := 18.0
	var _is_mystery := false
	var _points := PackedVector2Array()
	var _color := INK

	static func mystery() -> PageMark:
		var m := PageMark.new()
		m._is_mystery = true
		return m

	static func gesture(pts: PackedVector2Array, color: Color) -> PageMark:
		var m := PageMark.new()
		m._points = pts
		m._color = color
		return m

	func _ready() -> void:
		use_parent_material = false
		material = CanvasItemMaterial.new()

	func _draw() -> void:
		if _is_mystery:
			var font: Font = Lettering.PIXEL
			var fsize := 20
			var sz := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
			draw_string(font, Vector2(-sz.x * 0.5, sz.y * 0.32), "?",
				HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, INK)
			return
		if _points.size() < 2:
			return
		var bounds := GestureTemplates.bounds(_points)
		var extent := maxf(maxf(bounds.size.x, bounds.size.y), 1.0)
		var mid := bounds.get_center()
		var scale_to := BOX / extent
		var drawn := PackedVector2Array()
		for p in _points:
			drawn.append((p - mid) * scale_to)
		draw_polyline(drawn, Color(0.08, 0.05, 0.06, 0.35), 3.0)
		draw_polyline(drawn, _color, 1.8)
		draw_circle(drawn[0], 1.6, _color)
