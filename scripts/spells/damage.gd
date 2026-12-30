class_name Damage
extends RefCounted

## What KIND of harm a blow is, and the laws about it. A spell has a school (the color of its
## magic), but what a blow DOES to a body comes from its kind:
##   heat       sets a body alight (unless it is wet)
##   lightning  strikes a wet body harder
##   force      shatters a body that is frozen
## cold, piercing, dark and blood harm and nothing more (their effects are the spell's own: a chill,
## a bleed)
## The laws read the kind and never the school or the spell. A school gives its blows a kind here
## and nowhere else (`OF_SCHOOL`); a blow that is of another kind
## than its school's (a bolt of lightning, which is Fire's) says so by being in the group
## "lightning".

const HEAT := "heat"
const COLD := "cold"
const FORCE := "force"
const LIGHTNING := "lightning"
const PIERCING := "piercing"
const DARK := "dark"
const BLOOD := "blood"

const OF_SCHOOL := {"Fire": HEAT, "Water": COLD, "Air": FORCE, "Earth": FORCE, "Flora": PIERCING,
	"Shadow": DARK, "Blood": BLOOD}
# how much harder a frozen body is struck by force, as it breaks out of the ice
const SHATTER := 1.5


## The kind of a blow struck by something (a spell, a creature) of a school.
static func kind_of(school: String, by: Node = null) -> String:
	if is_instance_valid(by) and by.is_in_group("lightning"):
		return LIGHTNING
	return OF_SCHOOL.get(school, "")


## What a blow of this kind does to a body besides its harm, before the harm is dealt: the damage
## left to deal. Works on any body, a wizard or a creature.
static func laws(body: Node, amount: int, kind: String, by: Node = null) -> int:
	match kind:
		LIGHTNING:
			amount = Substances.shocked(body, amount)
		HEAT:
			Substances.ignite(body, burn_seconds_of(by), by)
	return amount


## How many seconds of burning a blow from `by` adds: its spell's own duration when set, else
## `Substances.BURN_SECONDS`.
static func burn_seconds_of(by: Node) -> float:
	if is_instance_valid(by):
		var name := ""
		if by.has_meta("spell"):
			name = String(by.get_meta("spell"))
		elif "spell" in by and by.spell is String:
			name = by.spell
		return burn_seconds_for(name)
	return Substances.BURN_SECONDS


## How many seconds of burning `spell_name` adds: its own `burn_seconds` when set, else
## `Substances.BURN_SECONDS`.
static func burn_seconds_for(spell_name: String) -> float:
	if SpellData.spells.has(spell_name):
		var own: float = SpellData.spells[spell_name].burn_seconds
		if own > 0.0:
			return own
	return Substances.BURN_SECONDS


## Whether a blow of this kind breaks a body out of the ice.
static func shatters(kind: String) -> bool:
	return kind == FORCE


## The harm of a blow as the one who struck it deals it: harder while their blood is racing.
static func from_the_striker(amount: int, by: Node) -> int:
	var striker := SpellTargets.striker_of(by)
	if striker != null and striker.adrenaline_time > 0.0:
		return roundi(amount * Wizard.ADRENALINE_DEALT)
	return amount


## Any blow of force, however light, breaks a frozen wizard out of the ice and does more for it.
## (A creature breaks out of its ice in its own `take_damage`.)
static func out_of_the_ice(body: Node, amount: int, kind: String) -> int:
	if body is Wizard and SpellTargets.decides() and shatters(kind) and body.is_frozen():
		amount = roundi(amount * SHATTER)
		body.thaw()
		Shatter.spawn(body.get_parent(), body.center(), Color("#cdeeff"))
		Sfx.cue("ice_block", "shatter", body.center())
	return amount
