class_name InsightTip
extends RefCounted

## While Insight is on, hovering an enemy or a wizard shows its health, weaknesses and resistances
## in a small tooltip. Reached as `arena.insight`.

const REACH := 40.0  # how close the pointer must be to an enemy for Insight to show it
const ASK_EVERY_MSEC := 250  # how often a machine asks the server about the rival under the pointer
const HOODED_WIZARD := "Hooded Wizard"  # what Insight calls the wizard in the player's own look

var arena: Arena
var _tip: PanelContainer
var _text: RichTextLabel
var _facts := {}  # under the dedicated server: wizard name -> what the server last said of them
var _asked_at := {}  # and when this machine last asked, by wizard name (msec)


func _init(owner_arena: Arena) -> void:
	arena = owner_arena


## The tooltip is a small panel on the screen's own layer.
func build(hud: Node) -> void:
	_tip = PanelContainer.new()
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.custom_minimum_size = Vector2(260, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(_text)
	hud.add_child(_tip)


## Whether the tooltip is showing, and what it says.
func shown() -> bool:
	return _tip.visible


func says() -> String:
	return _text.text


## What the server said of a rival (see Arena.ask_insight).
func learned(wizard_name: String, stamina: float, max_stamina: float, spells: Array) -> void:
	_facts[wizard_name] = {"stamina": stamina, "max": max_stamina, "spells": spells}


## What the server last said of a rival (empty before it has said anything).
func facts_of(wizard_name: String) -> Dictionary:
	return _facts.get(wizard_name, {})


func _server_answers() -> bool:
	return Net.server_drives and not Net.is_host()


func update() -> void:
	var body: Node2D = _body_under_pointer() if arena.revealed["insight"] else null
	_tip.visible = body != null
	if body == null:
		return
	if body is Wizard and _server_answers():
		var key := String(body.name)
		if Time.get_ticks_msec() - int(_asked_at.get(key, -1000)) >= ASK_EVERY_MSEC:
			_asked_at[key] = Time.get_ticks_msec()
			arena.reveal.ask_insight.rpc_id(1, key, arena.get_global_mouse_position())
	if body is Wizard and _server_answers() and not _facts.has(String(body.name)):
		_tip.visible = false  # (nothing is said of a rival until the server has answered)
		return
	_text.text = _about_wizard(body) if body is Wizard else _about_creature(body)
	var screen := arena.get_viewport().get_visible_rect().size
	var tip_size := _tip.get_combined_minimum_size()
	# kept on the screen, even with a long list
	_tip.position = ((arena.get_viewport().get_mouse_position() + Vector2(18,
		18)).min(screen - tip_size - Vector2(8, 8)).max(Vector2(8, 8)))


## A rival wizard's stamina is shown nowhere else, and the spells it has pages for, each in the
## color of its school.
func _about_wizard(wizard: Wizard) -> String:
	var title := HOODED_WIZARD  # every wizard is called this, whatever it wears
	var desc: String = Mob.kinds["dark_wizard"].desc
	var stamina := wizard.stamina
	var max_stamina := wizard.max_stamina
	var known: Array = []
	if _server_answers():
		var facts: Dictionary = _facts.get(String(wizard.name),
			{"stamina": 0.0, "max": 0.0, "spells": []})
		stamina = facts["stamina"]
		max_stamina = facts["max"]
		known = facts["spells"]
	else:
		for spell_name: String in SpellData.spells:
			if wizard.ledger.knows_spell(spell_name):
				known.append(spell_name)
	var out := (
		"[b]%s[/b]   Stamina %d / %d\n[i]%s[/i]"
		% [title, stamina, max_stamina, desc]
	)
	var lines := ""
	for spell_name: String in SpellData.spells:
		if known.has(spell_name):
			var color: Color = SpellData.SCHOOL_COLORS[SpellData.spells[spell_name].school]
			lines += "\n[color=#%s]%s[/color]" % [color.lightened(0.15).to_html(false), spell_name]
	return out + "\n\nKnows:" + lines


func _about_creature(mob: Mob) -> String:
	var data: MobKind = Mob.kinds[mob.kind]
	var weak := _school(data.weak) if data.weak != "" else "nothing"
	var resist := _school(data.resist) if data.resist != "" else "nothing"
	return (
		"[b]%s[/b]   Stamina %d / %d\nWeak to %s\nResists %s\n[i]%s[/i]"
		% [data.display_name, mob.hp, mob.max_hp, weak, resist, data.desc]
	)


## The enemy or the other wizard closest to the pointer, if it is within reach.
func _body_under_pointer() -> Node2D:
	var pointer := arena.get_global_mouse_position()
	var others := (
		arena.get_tree().get_nodes_in_group("mobs") + arena.get_tree().get_nodes_in_group("wizards")
	).filter(
		func(body: Node2D) -> bool:
			return body != arena.player and not (body is Wizard and (
					WizardStatus.is_unseen(body as Wizard) or (body as Wizard).out_of_sight))
	)
	return SpellTargets.nearest_to(others, pointer, REACH)


func _school(school: String) -> String:
	return "[color=#%s]%s[/color]" % [SpellData.SCHOOL_COLORS[school].to_html(false),
		SpellData.school_name(school)]
