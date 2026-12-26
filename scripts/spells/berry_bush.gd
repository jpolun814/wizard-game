class_name BerryBush
extends FloraSpell

## Berry Bush: a low bush that sprouts where it is drawn, with three berries on it. Anyone who
## stands beside it and presses Tab eats one and mends (`Mending.give_at_once`), the caster's rivals
## as readily as the caster; a berry eaten by a wizard with nothing to mend is used up all the same,
## so it can be eaten to keep it from others. Berries do not grow back. The bush stays for the rest
## of the world while it has berries, withers once it is bare, and burns like any plant.
## In a network game the host says who gets each berry, so two never eat the same one.

const BERRIES := 3
const ART := [
	preload("res://art/props/berry_bush_0.png"),
	preload("res://art/props/berry_bush_1.png"),
	preload("res://art/props/berry_bush_2.png"),
	preload("res://art/props/berry_bush_3.png"),
]
const REACH := Vector2(36.0, 50.0)  # how far from its middle someone is still beside it
const MIDDLE := 40.0       # how far over the ground the middle of someone beside it is
const GROW_SECONDS := 0.5
const WITHER_SECONDS := 1.5

var caster: Wizard  # set by the recipe before it enters the tree
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var berries := BERRIES
var gives := 0.0  # the maximum stamina one berry mends, grown with the level in _ready
var _age := 0.0
var _withered := 0.0
var _sprite: Sprite2D
var _hint: Label


## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Berry Bush"


func _ready() -> void:
	gives = SpellData.spells["Berry Bush"].heal_at(level)
	add_to_group("food")
	add_to_group("danger")
	_sprite = Sprite2D.new()
	_sprite.texture = ART[berries]
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0.0, -ART[berries].get_height() * 0.5 + 1.0)
	_sprite.scale = Vector2(1.0, 0.05)
	_sprite.z_index = 1
	add_child(_sprite)
	create_tween().tween_property(_sprite, "scale:y", 1.0,
		GROW_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color("#ffe9a0"))
	_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.position = Vector2(-90.0, -112.0)  # over a wizard's head
	_hint.size = Vector2(180.0, 20.0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "Press Tab to eat"
	_hint.visible = false
	_hint.z_index = 3
	add_child(_hint)
	Sfx.cue("Berry Bush", "rustle", global_position, -6.0)


func _physics_process(delta: float) -> void:
	_age += delta
	var height := float(ART[BERRIES].get_height())
	_burn(delta, Rect2(global_position + Vector2(-REACH.x * 0.5, -height),
		Vector2(REACH.x, height)))
	if berries <= 0:
		_withered += delta
		_sprite.modulate.a = 1.0 - _withered / WITHER_SECONDS
		if _withered >= WITHER_SECONDS:
			queue_free()
	var player := get_tree().get_first_node_in_group("player") as Wizard
	# (a page or a bell under the same spot takes the Tab first)
	_hint.visible = (player != null and not player.dead and is_under(player)
		and not WizardHand.tab_has_a_read(player))


## True when this wizard stands beside it and there is a berry to eat.
func is_under(wizard: Node2D) -> bool:
	if berries <= 0 or is_queued_for_deletion():
		return false
	var off := SpellTargets.center_of(wizard) - (global_position + Vector2(0.0, -MIDDLE))
	return absf(off.x) < REACH.x and absf(off.y) < REACH.y


## A wizard eats one berry. A person's machine asks the host, which answers on every machine; under
## the dedicated server the server reads their Tab itself, so their machine asks nothing.
func eat(wizard: Wizard) -> void:
	if Net.online() and not Net.is_host():
		if SpellTargets.decides():
			_ask_to_eat.rpc_id(1)
		return
	_eaten(String(wizard.name))
	Net.send(self, &"_eaten", [String(wizard.name)])


## On the host. The dedicated server is asked nothing (see `eat`).
@rpc("any_peer", "call_remote", "reliable")
func _ask_to_eat() -> void:
	if Net.server_drives:
		return
	var asker := get_parent().get_node_or_null(
		WizardNet.name_for(multiplayer.get_remote_sender_id())) as Wizard
	if asker != null and not asker.dead and is_under(asker):
		eat(asker)


## On every machine: a berry goes, and whoever ate it is mended on the machine that drives them.
@rpc("authority", "call_remote", "reliable")
func _eaten(wizard_name: String) -> void:
	if berries <= 0:
		return
	berries -= 1
	_sprite.texture = ART[berries]
	Sfx.cue("Berry Bush", "eat", global_position, -4.0)
	var wizard := get_parent().get_node_or_null(NodePath(wizard_name)) as Wizard
	if wizard != null and not wizard.is_likeness():
		wizard.mending.give_at_once(gives)


## What an AI wizard that sees it keeps (see SeenPage): the berries left, what each mends and how
## near one has to stand.
func sight_facts() -> Dictionary:
	return {"servings": berries, "gives": gives, "reach": REACH, "middle": MIDDLE}


func danger_at(_point: Vector2) -> bool:
	return false


## Seconds it takes to go, once what undoes it has got to it.
func goes_in() -> float:
	return burn_seconds


func undone_by() -> Array:
	return Perils.PLANT


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return super() + PackedStringArray(["_age", "berries", "_withered"])


func show_standing(_said: Dictionary) -> void:
	super(_said)
	_sprite.texture = ART[maxi(berries, 0)]
