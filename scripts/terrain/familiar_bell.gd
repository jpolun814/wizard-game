class_name FamiliarBell
extends FallingPage

## A familiar's bell (33_familiars.md): a hand bell, enameled in its school's color and glowing with
## it, so the school can be seen from afar. Standing under it and pressing Tab bonds the wizard with
## the familiar that answers to it (`Arena.bond`); the bell goes, and the bell of a familiar the
## wizard had before is put down on the same spot. It is a FallingPage, so in the sky it drifts as
## the pages do; on the ground it stays where it lies. It is not a page: it is in the "bells" group
## and never in "pages".

const PICTURE := {
	"Fire": preload("res://art/familiars/bell_fire.png"),
	"Water": preload("res://art/familiars/bell_water.png"),
	"Air": preload("res://art/familiars/bell_air.png"),
	"Earth": preload("res://art/familiars/bell_earth.png"),
	"Flora": preload("res://art/familiars/bell_flora.png"),
	"Shadow": preload("res://art/familiars/bell_shadow.png"),
	"Blood": preload("res://art/familiars/bell_blood.png"),
}
const BOB := 6.0
# its glow is gentler than a page's: at a page's strength the middle burns white, and the bright
# schools all look alike
const HALO := 0.45
const LIGHT := 0.3

var school := ""
# the bells of the waiting room and the spell lab: bonding does not use one up, and none is left
# behind, so there is always one more to try
var endless := false


func _enter_tree() -> void:
	# (a ground bell keeps the place it was given; only a sky one drifts from its home)
	if box.size != Vector2.ZERO:
		position = _at()


func _ready() -> void:
	z_index = 3
	add_to_group("bells")
	var glow: Color = SpellData.SCHOOL_COLORS[school]
	_sprite = Sprite2D.new()
	_sprite.texture = PICTURE[school]
	_sprite.material = _outlined(glow.lightened(0.2))
	add_child(_sprite)
	_glow = glow  # (the light a page gives is PagePickup's, in the bell's own color)
	material = Fx.additive()
	self_modulate.a = HALO  # (the halo this node draws itself; the bell is a child)
	PagePickup.glow_of(self, glow, FLOAT, LIGHT)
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
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(-96.0, -FLOAT - 96.0, 192.0, 192.0)
	notifier.screen_entered.connect(_set_on_screen.bind(true))
	notifier.screen_exited.connect(_set_on_screen.bind(false))
	add_child(notifier)
	_set_on_screen(false)


func _set_on_screen(shown: bool) -> void:
	var light := get_node_or_null("GlowLight") as PointLight2D
	if light != null:
		light.enabled = shown
	var sparks := get_node_or_null("GlowSparks") as CPUParticles2D
	if sparks != null:
		sparks.emitting = shown
		sparks.visible = shown
	set_meta("on_screen", shown)


## The bell bobs and turns as its page does; a sky one drifts with the falling pages.
func _physics_body(delta: float) -> void:
	_t += delta
	if box.size != Vector2.ZERO:
		position = _at()
	if not bool(get_meta("on_screen", true)):
		return
	_sprite.position = Vector2(0.0, -FLOAT + sin(_t * 2.0) * BOB)
	_sprite.rotation = sin(_t * 1.3) * 0.06
	var strength := 0.75 + 0.25 * sin(_t * 3.0)
	(_sprite.material as ShaderMaterial).set_shader_parameter("strength", strength)
	var wizard := get_tree().get_first_node_in_group("player") as Wizard
	_hint.visible = wizard != null and is_under(wizard) and gives(wizard.ledger)
	queue_redraw()


## A bell gives its bond to any wizard whose book has another familiar (or none). In the waiting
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


## What an AI wizard that sees it keeps: the school it is, so it can weigh the bond (see
## SeenPage.bell).
func sight_facts() -> Dictionary:
	var out := super.sight_facts()
	out["bell"] = school
	return out


## A bell holds no page: reading one is a bond, not a read (see Arena.bond).
func pages_here() -> Array[String]:
	return []


func new_pages(_ledger: Ledger) -> Array[String]:
	return []


## The bell the wizard stands under that it can bond with, or null. A page in reach is read first
## (WizardHand.read_underfoot), so this is asked only when no page is.
static func bell_underfoot(tree: SceneTree, wizard: Wizard) -> FamiliarBell:
	if wizard == null or wizard.dead:
		return null
	for bell: FamiliarBell in tree.get_nodes_in_group("bells"):
		if not bell.is_queued_for_deletion() and bell.is_under(wizard) \
				and bell.gives(wizard.ledger):
			return bell
	return null
