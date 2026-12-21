class_name FamiliarBottle
extends FallingPage

## A familiar's bottle (33_familiars.md): a round corked flask that glows in its school's color, so
## the
## school can be seen from afar. Standing under it and pressing Tab bonds the wizard with that
## familiar (`Arena.bond`); the bottle goes, and a familiar the wizard had before is put in a bottle
## on the same spot. It is a FallingPage, so in the sky it drifts as the pages do; on the ground it
## stays where it lies. It is not a page: it is in the "bottles" group and never in "pages".

const PICTURE := {
	"Fire": preload("res://art/familiars/bottle_fire.png"),
	"Water": preload("res://art/familiars/bottle_water.png"),
	"Air": preload("res://art/familiars/bottle_air.png"),
	"Earth": preload("res://art/familiars/bottle_earth.png"),
	"Flora": preload("res://art/familiars/bottle_flora.png"),
	"Shadow": preload("res://art/familiars/bottle_shadow.png"),
	"Blood": preload("res://art/familiars/bottle_blood.png"),
}
const BOB := 6.0

var school := ""
# the bottles of the waiting room and the spell lab: bonding does not use one up, and none is left
# behind, so there is always one more to try
var endless := false


func _enter_tree() -> void:
	# (a ground bottle keeps the place it was given; only a sky one drifts from its home)
	if box.size != Vector2.ZERO:
		position = _at()


func _ready() -> void:
	z_index = 3
	add_to_group("bottles")
	var glow: Color = SpellData.SCHOOL_COLORS[school]
	_sprite = Sprite2D.new()
	_sprite.texture = PICTURE[school]
	_sprite.material = _outlined(glow.lightened(0.2))
	add_child(_sprite)
	_glow = glow  # (the light a page gives is PagePickup's, in the bottle's own color)
	material = Fx.additive()
	PagePickup.glow_of(self, glow, FLOAT)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color("#ffe9a0"))
	_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.position = Vector2(-90.0, -FLOAT - 70.0)
	_hint.size = Vector2(180.0, 20.0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "Press Tab to bond"  # the owner's line (33_familiars.md)
	_hint.visible = false
	add_child(_hint)


## The bottle bobs and turns as its page does; a sky one drifts with the falling pages.
func _physics_body(delta: float) -> void:
	_t += delta
	if box.size != Vector2.ZERO:
		position = _at()
	_sprite.position = Vector2(0.0, -FLOAT + sin(_t * 2.0) * BOB)
	_sprite.rotation = sin(_t * 1.3) * 0.06
	var strength := 0.75 + 0.25 * sin(_t * 3.0)
	(_sprite.material as ShaderMaterial).set_shader_parameter("strength", strength)
	var wizard := get_tree().get_first_node_in_group("player") as Wizard
	_hint.visible = wizard != null and is_under(wizard) and gives(wizard.ledger)
	queue_redraw()


## A bottle gives its bond to any wizard whose book has another familiar (or none). In the waiting
## room
## and the lab (`endless`) that is every wizard; on the ground a wizard whose book holds everything
## (the waiting room's) has no use for one.
func gives(ledger: Ledger) -> bool:
	if ledger.familiar == school:
		return false
	return endless or not ledger.everything


## The same reach as a page on the ground, and as a falling page in the sky.
func is_under(wizard: Node2D) -> bool:
	if box.size != Vector2.ZERO:
		return super.is_under(wizard)
	return reaches(SpellTargets.center_of(wizard))


## A living spirit trapped in glass: rising cork-neck bubbles that spiral upward and pop into
## faint diamond glints distinguish a bottle from a loose spellbook page.
func _draw() -> void:
	super._draw()
	var center := Vector2(0.0, -FLOAT) + Vector2(0.0, sin(_t * 2.0) * BOB)
	var col := _glow.lightened(0.28)
	# Soft cork-neck bubbles drifting upward in a gentle spiral and popping into faint glints.
	var neck := center + Vector2(0.0, -14.0)
	for i in 5:
		var life := fposmod(_t * 0.52 + float(i) / 5.0, 1.0)
		var bx := sin(_t * 2.4 + float(i) * 1.9 + life * 4.5) * (4.0 + life * 9.0)
		var by := -life * 34.0
		var pos := neck + Vector2(bx, by)
		var ba := sin(life * PI) * 0.85
		var rad := 1.8 + life * 2.8
		if life < 0.82:
			draw_circle(pos, rad, Color(col.r, col.g, col.b, ba * 0.22))
			draw_arc(pos, rad, 0.0, TAU, 10, Color(col.r, col.g, col.b, ba * 0.72), 1.1)
			draw_circle(pos + Vector2(-rad * 0.32, -rad * 0.32), maxf(0.7, rad * 0.25),
				Color(1.0, 0.98, 0.92, ba * 0.85))
		else:
			ArcaneFx.draw_spark(self, pos, 3.0 * (1.0 - (life - 0.82) / 0.18) + 1.0, col, ba)


## What an AI wizard that sees it keeps: the school it is, so it can weigh the bond (see
## SeenPage.bottle).
func sight_facts() -> Dictionary:
	var out := super.sight_facts()
	out["bottle"] = school
	return out


## No page is in a bottle: reading one is a bond, not a read (see Arena.bond).
func pages_here() -> Array[String]:
	return []


func new_pages(_ledger: Ledger) -> Array[String]:
	return []


## The bottle the wizard stands under that it can bond with, or null. A page in reach is read first
## (WizardHand.read_underfoot), so this is asked only when no page is.
static func bottle_underfoot(tree: SceneTree, wizard: Wizard) -> FamiliarBottle:
	if wizard == null or wizard.dead:
		return null
	for bottle: FamiliarBottle in tree.get_nodes_in_group("bottles"):
		if not bottle.is_queued_for_deletion() and bottle.is_under(wizard) \
				and bottle.gives(wizard.ledger):
			return bottle
	return null
