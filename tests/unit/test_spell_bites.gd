extends GutTest

## Going into a spell that goes on harming costs at once, whenever it happens, and staying in costs
## no faster than the spell says (#426). Each counted its beat for everyone at once, so a quick dip
## between two beats went free. A thundercloud's stings were the same.
##
## Each is held open and still (its age and life pinned, its puffs stopped), and moved to the body
## and away again.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")
const AWAY := Vector2(-5000.0, 0.0)
const STAY_TICKS := 180  # three seconds: enough for several bites per spell
const SPELLS := ["Firewall", "Icicles", "Stalagmite", "Fire Breath", "Spore Puff", "Fire whirl",
	"Thundercloud"]

var _lab: Lab
var _me: Wizard
var _spot: Vector2
var _body: Node2D  # whom the thing under test is brought to
var _thing: Node2D
var _clouds: Array[SkyCloud] = []  # their world's age is told them, as a world does
var _hits: Array[int] = []


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	_lab.player.set_physics_process(false)  # (or it falls out of the room, and the room starts over)
	_lab.player.global_position = Vector2(-9000.0, -9000.0)
	_spot = TestStage.floor_spot(_lab, -10)
	_me = WIZARD_SCENE.instantiate()
	_me.human = false
	_lab.add_child(_me)
	_me.global_position = _spot
	_me.max_stamina = 1000.0
	_me.stamina = 1000.0
	_me.damaged.connect(_note)
	_body = _me
	_hits = []
	get_tree().physics_frame.connect(_each_tick)
	await wait_physics_frames(5)


func after_each() -> void:
	get_tree().physics_frame.disconnect(_each_tick)
	for node: Node in _lab.get_children():
		if (node is Firewall or node is Icicle or node is Stalagmite or node is FireBreath
				or node is SporePuff or node is Tornado or node is SkyCloud or node is Mob):
			node.queue_free()
	_clouds.clear()
	_me.queue_free()
	await wait_physics_frames(3)


## A burn a flame has set bites on a beat of its own: it is put out, so only the spell is counted.
func _each_tick() -> void:
	if is_instance_valid(_me):
		_me.burning_time = 0.0
	for cloud: SkyCloud in _clouds:
		cloud.seconds += 1.0 / Engine.physics_ticks_per_second
	if is_instance_valid(_thing) and _thing is SporePuff:
		for puff: Dictionary in _thing.get("_puffs"):
			puff["vel"] = Vector2.ZERO  # (spores rise, and would leave a creature that stands still)


func _note(amount: int) -> void:
	_hits.append(amount)


func _taken() -> int:
	return _hits.reduce(func(sum: int, one: int) -> int: return sum + one, 0)


## Makes one of the things, away from everyone; `_put_in` brings it to the body.
func _make(spell: String) -> void:
	match spell:
		"Firewall":
			var fire := Firewall.new()
			_lab.add_child(fire)
			fire.setup("Firewall", _spot, 0.0)
			fire._age = Firewall.WARN
			fire._life = INF
			_thing = fire
		"Icicles":
			var icicle := Icicle.new()
			icicle.polygon = PackedVector2Array([Vector2(-30, 0), Vector2(30, 0), Vector2(0, 80)])
			_lab.add_child(icicle)
			icicle.setup("Icicles", _spot + AWAY, 0.0)
			_thing = icicle
		"Stalagmite":
			var spike := Stalagmite.new()
			spike.polygon = PackedVector2Array([Vector2(-30, 0), Vector2(30, 0), Vector2(0, -90)])
			spike.rock = _lab.earth_texture()
			_lab.add_child(spike)
			spike.setup("Stalagmite", _spot + AWAY, 0.0)
			_thing = spike
		"Fire Breath":
			var breath := FireBreath.new()
			breath.dice = _lab.state.dice.branch()
			breath.caster = _lab.player
			_lab.add_child(breath)
			breath._puffs = [{"pos": _spot + AWAY, "vel": Vector2.ZERO, "age": 0.0, "life": 1.0e9,
				"size": 1.0, "stopped": true}]
			_thing = breath
		"Spore Puff":
			var puff := SporePuff.new()
			puff.dice = _lab.state.dice.branch()
			puff.caster = _lab.player
			_lab.add_child(puff)
			puff._puffs = [{"pos": _spot + AWAY, "born": _spot + AWAY * 2.0, "vel": Vector2.ZERO,
				"age": -1.0e9, "size": 1.0, "stopped": true}]
			_thing = puff
		"Fire whirl":
			var tornado := Tornado.new()
			tornado.dice = _lab.state.dice.branch()
			tornado.position = _spot + Vector2(0.0, -20.0)
			_lab.add_child(tornado)
			tornado.life = INF
			tornado._catch_fire()
			_thing = tornado
		"Thundercloud":
			var cloud := SkyCloud.new()
			cloud.storm = true
			cloud.span = Rect2(-100000.0, -100000.0, 200000.0, 200000.0)
			cloud.period = 1.0e9  # (no bolt)
			cloud.rise = 0.0
			cloud.home = _spot + AWAY
			_lab.add_child(cloud)
			_clouds.append(cloud)
			_thing = cloud
	_take_out()


func _put_in() -> void:
	var center := SpellTargets.center_of(_body)
	if _thing is FireBreath or _thing is SporePuff:
		_thing.get("_puffs")[0]["pos"] = center
		return
	if _thing is SkyCloud:
		(_thing as SkyCloud).home = center
		return
	if _thing is Tornado:
		(_thing as Tornado)._flung[_body] = INF  # (or it is thrown out of the funnel)
		_thing.global_position = center
	elif _thing is Icicle:
		_thing.global_position = center + Vector2(0.0, -20.0)
	elif _thing is Stalagmite:
		(_thing as Stalagmite)._rising.kill()
		_thing.scale = Vector2.ONE
		_thing.global_position = _body.global_position
	else:  # the Firewall: its middle half its height over the feet
		_thing.global_position = _body.global_position - Vector2(0.0, Firewall.HEIGHT * 0.5)


func _take_out() -> void:
	var away := _spot + AWAY
	if _thing is FireBreath or _thing is SporePuff:
		_thing.get("_puffs")[0]["pos"] = away
	elif _thing is SkyCloud:
		(_thing as SkyCloud).home = away
	else:
		_thing.global_position = away


## Five dips of a tenth of a second, out of step with the beat a shared clock could be at: how many
## did not cost just once.
func _missed_dips() -> int:
	var missed := 0
	var apart := 67 if _thing is SkyCloud else 37  # (longer than its beat, and out of step with it)
	for dip in 5:
		var before := _hits.size()
		_put_in()
		await wait_physics_frames(6)
		_take_out()
		await wait_physics_frames(apart)
		if _hits.size() != before + 1:
			missed += 1
	return missed


## Ticks between two bites of each, as each has always come.
func _beat(spell: String) -> int:
	return {"Fire Breath": 13, "Thundercloud": 60}.get(spell, 31)


func _check_dips_and_stay(spell: String) -> void:
	_make(spell)
	await wait_physics_frames(3)
	var missed: int = await _missed_dips()
	assert_eq(missed, 0, "%s: dips that did not cost once" % spell)
	await wait_physics_frames(67 if _thing is SkyCloud else 35)
	_hits.clear()
	var began := Engine.get_physics_frames()
	_put_in()
	await wait_physics_frames(STAY_TICKS)
	# (GUT's waits take a tick or so more than asked, so the ticks that went by are counted)
	var ticks := Engine.get_physics_frames() - began
	gut.p("%s: %d dips of five missed; %d bites, %d harm in %d ticks"
		% [spell, missed, _hits.size(), _taken(), ticks])
	var most := ceili(ticks / float(_beat(spell)))
	assert_between(_hits.size(), most - 1, most, "%s: bites in three seconds" % spell)


func test_firewall() -> void:
	await _check_dips_and_stay("Firewall")


func test_icicles() -> void:
	await _check_dips_and_stay("Icicles")


func test_stalagmite() -> void:
	await _check_dips_and_stay("Stalagmite")


func test_fire_breath() -> void:
	await _check_dips_and_stay("Fire Breath")


func test_spore_puff() -> void:
	await _check_dips_and_stay("Spore Puff")


func test_fire_whirl() -> void:
	await _check_dips_and_stay("Fire whirl")


func test_thundercloud() -> void:
	await _check_dips_and_stay("Thundercloud")


## A creature that stands still in the wizard's place, to be brought the things from now on.
func _bring_a_creature() -> Mob:
	_me.global_position = _spot + AWAY * 2.0
	_me.set_physics_process(false)
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = "dummy"
	mob.position = _spot
	_lab.add_child(mob)
	await wait_physics_frames(90)
	mob.set_physics_process(false)
	mob.hp = 100000
	mob.hurt.connect(_note)
	_body = mob
	return mob


## A creature has no safety after a blow: only the spell's own count keeps it to its beat.
func test_a_creature_pays_as_a_wizard_does() -> void:
	var mob: Mob = await _bring_a_creature()
	for spell: String in SPELLS:
		if spell == "Thundercloud":
			continue  # (it stings wizards only)
		_make(spell)
		mob.hp = 100000
		await wait_physics_frames(3)
		_hits.clear()
		var missed: int = await _missed_dips()
		assert_eq(missed, 0, "%s: dips that did not cost once" % spell)
		await wait_physics_frames(35)
		_hits.clear()
		var began := Engine.get_physics_frames()
		_put_in()
		await wait_physics_frames(STAY_TICKS)
		var ticks := Engine.get_physics_frames() - began
		gut.p("creature, %s: %d dips of five missed; %d bites, %d harm in %d ticks"
			% [spell, missed, _hits.size(), _taken(), ticks])
		var most := ceili(ticks / float(_beat(spell)))
		assert_between(_hits.size(), most - 1, most, "%s: bites in three seconds" % spell)
		_take_out()
		_thing.queue_free()
		await wait_physics_frames(3)


## The columns of one wall and the spikes of one cast are one harm; two casts are two. A creature
## has no safety after a blow to hide a second bite behind.
func test_one_cast_harms_no_faster_than_one_of_its_nodes() -> void:
	await _check_one_cast("wizard")


func test_one_cast_harms_a_creature_no_faster_than_one_of_its_nodes() -> void:
	await _bring_a_creature()
	await _check_one_cast("creature")


func _check_one_cast(who: String) -> void:
	for spell: String in ["Firewall", "Stalagmite", "Icicles"]:
		for casts: int in [1, 2]:
			var shared := RefCounted.new()
			var made: Array[Node2D] = []
			for k in 2:
				_make(spell)
				if casts == 1:
					(_thing as SpellEffect).cast_source = shared
				made.append(_thing)
			await wait_physics_frames(3)
			_hits.clear()
			var began := Engine.get_physics_frames()
			for node: Node2D in made:
				_thing = node
				_put_in()
			await wait_physics_frames(90)
			var each := ceili((Engine.get_physics_frames() - began) / 31.0)
			gut.p("%s, two nodes of %d cast(s) on a %s: %d bites, %d harm" % [spell, casts, who,
				_hits.size(), _taken()])
			assert_between(_hits.size(), (each - 1) * casts, each * casts,
				"%s, %d casts on a %s" % [spell, casts, who])
			for node: Node2D in made:
				node.queue_free()
			await wait_physics_frames(40)


## Right after a bolt the safety of its blow is on whoever it struck: the sting that falls due is a
## second later, not lost.
func test_a_bolt_stands_for_that_seconds_sting() -> void:
	_make("Thundercloud")
	var cloud := _thing as SkyCloud
	_put_in()
	await wait_physics_frames(45)  # (past the safety from the sting of getting in)
	_hits.clear()
	cloud._strike(0)
	await wait_physics_frames(50)
	assert_eq(_hits.size(), 1, "the bolt alone")
	await wait_physics_frames(20)
	assert_eq(_hits.size(), 2, "and the sting a second after it")
	assert_eq(_hits.back(), SkyCloud.CRACKLE)


## A sting then would leave the wizard safe from the bolt, which falls within the moment after it.
func test_the_second_before_a_bolt_has_no_sting() -> void:
	_make("Thundercloud")
	var cloud := _thing as SkyCloud
	_clouds.clear()  # (its age stands still)
	cloud.period = 5.0
	cloud.seconds = 4.5
	cloud._fired = 0
	await wait_physics_frames(3)
	_hits.clear()
	_put_in()
	await wait_physics_frames(20)
	assert_eq(_hits.size(), 0)
