class_name FloraSpell
extends Node2D

## What every plant spell shares: it is flammable. Fire that touches it sets it alight, and after a
## moment of burning
## it is gone. Plants are in the "flora" group, and in "lasting".

const BURN_SECONDS := 1.4

var burn_seconds := BURN_SECONDS  # a bigger plant takes longer to burn down
var _burning := 0.0  # counts up from zero once the plant is on fire
var _gone := false   # it has burned away
var _burn_box := Rect2()  # where it took light
var _fire: Node2D          # its flames, while it burns


func _enter_tree() -> void:
	add_to_group("flora")
	add_to_group("lasting")


## Call every physics frame with the box the plant fills. Fire in the box lights it, and it burns
## away after a moment.
func _burn(delta: float, box: Rect2) -> void:
	if _gone:
		return
	if _burning <= 0.0:
		# (a person's copy of the server's plant is not lit by this machine's fire: the server
		# lights it, and says so: see heard)
		if (SpellTargets.decides() and FireQueries.fire_touching(get_tree(), box)
				and not _doused(box)):
			if ThingNet.decides(self):
				ThingNet.tell(self, [box])
			_ignite(box)
		return
	_burning += delta
	if _burning >= burn_seconds:
		_gone = true
		Fx.smoke(get_parent(), box.get_center(), Color(0.2, 0.2, 0.2, 0.5), 6, 24.0, 40.0)
		_burned_down()


func is_burning() -> bool:
	return _burning > 0.0


## The machine that decides says this plant has caught fire, over this box (see ThingNet).
func heard(what: Array) -> void:
	if _burning <= 0.0 and not _gone:
		_ignite(what[0])


## Sets the plant alight: a fire scattered over it (see Flames), and the sound of it catching.
## Whose sounds the plant makes: the spell that grew it (each plant says so).
func spell_owner() -> String:
	return ""


func _ignite(box: Rect2) -> void:
	_burning = 0.001
	_burn_box = box
	var area := _flame_area(box)
	_fire = Flames.lay(self, area, int(box.position.x * 3.0 + box.position.y), box.size.y * 0.5)
	Sfx.cue(spell_owner(), "fire", box.get_center(), -4.0)


## Where the flames stand on it once it is alight, of the box it fills.
func _flame_area(box: Rect2) -> Rect2:
	return box


## Whether water lies where its flames would stand, so that it cannot catch.
func _doused(box: Rect2) -> bool:
	var there := Pieces.new()
	var area := _flame_area(box)
	var shape := RectangleShape2D.new()
	shape.size = area.size
	there.add(shape, Transform2D(0.0, area.get_center()))
	return Elements.washed(get_tree(), there)


func flame_shape() -> Touching:
	return Flames.shape(_fire)


func flame_points() -> PackedVector2Array:
	return PackedVector2Array([_burn_box.get_center()])


## Put out by water or cold before it has burned away: the plant stays.
func quench() -> void:
	_burning = 0.0
	_fire.queue_free()
	_fire = null


## What happens when the plant has burned away. Most simply vanish.
func _burned_down() -> void:
	queue_free()


## The ground or bough a plant stands on at a point: a point inside the earth (a line drawn on a
## slope) is lifted to the surface, and one in the air drops to what is below it.
func _ground_at(point: Vector2) -> Vector2:
	return SpellTargets.drawn_ground(get_world_2d(), point)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_burning", "_burn_box"])


func show_standing(_said: Dictionary) -> void:
	if _burning > 0.0:
		var burnt := _burning
		_burning = 0.0
		_ignite(_burn_box)
		_burning = burnt
