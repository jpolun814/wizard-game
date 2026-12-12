class_name PageFlight
extends Node2D

## The pages of a reading fly to the one who reads them, one at a time, from where they lay. As each
## reaches the wizard its name rises beside them, in its school's color
## (a chant's in gold). The pages are already in the book when this begins: it is what a reader
## sees, nothing more. A fallen wizard's book is read the same way.

# seconds from one page setting off to the next (owner, 2026-11-22: no more than 0.2; the names stay
# up longer instead)
const STAGGER := 0.2
const NAME_LIFE := 2.6  # seconds a page's name stays on the screen
# the names stack in this many rows, so pages that arrive close together do not write over each
# other
const NAME_ROWS := 8
const FLIGHT := 0.55   # seconds a page takes to reach the wizard
const ROWS_META := "page_name_rows"  # on the room: the rows the names on screen are using
# the drawing of a spell's shape fits a square this many pixels wide, beside its name
const GESTURE_SIZE := 24.0
const GESTURE_GAP := 8.0    # the space between a name and its drawing
const CHANT_COLOR := Color("#ffe9a0")

var wizard: Wizard
var from := Vector2.ZERO
var pages: Array[String] = []
var _done := 0


## How long the whole reading takes, from the first page setting off to the last one arriving.
static func seconds_for(count: int) -> float:
	return maxf(count - 1, 0) * STAGGER + FLIGHT


## Sends these pages from a point to a wizard.
static func send(parent: Node, at: Vector2, to: Wizard, names: Array[String]) -> void:
	if parent == null or names.is_empty() or not is_instance_valid(to):
		return
	var flight := PageFlight.new()
	flight.from = at
	flight.wizard = to
	flight.pages = names
	parent.add_child(flight)


func _ready() -> void:
	for k in pages.size():
		get_tree().create_timer(k * STAGGER).timeout.connect(_launch.bind(pages[k], k))


## The color a page is shown in: its school's, or gold for a chant.
static func color_of(page: String) -> Color:
	if SpellData.spells.has(page):
		return SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
	return CHANT_COLOR


func _launch(page: String, index: int) -> void:
	if not is_instance_valid(wizard):
		_finish()
		return
	var color := color_of(page)
	var sprite := Sprite2D.new()
	sprite.texture = PagePickup.TUMBLE
	sprite.hframes = PagePickup.TUMBLE_FRAMES
	sprite.frame = (index * 5) % PagePickup.TUMBLE_FRAMES
	var outline := ShaderMaterial.new()
	outline.shader = PagePickup.OUTLINE
	outline.set_shader_parameter("outline_color", color.lightened(0.2))
	sprite.material = outline
	sprite.z_index = 20
	sprite.global_position = from
	get_parent().add_child(sprite)
	Fx.burst(get_parent(), from, color, 6, 70.0, 0.3, true)
	var way := create_tween()
	way.tween_method(_fly.bind(sprite, from, index), 0.0, 1.0,
		FLIGHT).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	way.tween_callback(_arrive.bind(sprite, page, color, index))


## One step of a page's flight: toward where the wizard is now, in a little arc, and turning as it
## goes.
func _fly(progress: float, sprite: Sprite2D, start: Vector2, index: int) -> void:
	if not is_instance_valid(sprite):
		return
	var target := SpellTargets.center_of(wizard) if is_instance_valid(wizard) else start
	sprite.global_position = start.lerp(target, progress) + Vector2(0.0, -sin(progress * PI) * 50.0)
	# it turns over as it flies, as paper does, and no longer spins like a board
	sprite.frame = (int(progress * 18.0) + index * 5) % PagePickup.TUMBLE_FRAMES
	sprite.rotation = sin(progress * TAU + float(index)) * 0.5
	sprite.scale = Vector2.ONE * (1.0 - 0.45 * progress)


func _arrive(sprite: Sprite2D, page: String, color: Color, _index: int) -> void:
	if is_instance_valid(sprite):
		sprite.queue_free()
	if is_instance_valid(wizard):
		var at := SpellTargets.center_of(wizard)
		Fx.burst(get_parent(), at, color, 12, 110.0, 0.4, true)
		Fx.pop(get_parent(), at, "circle_05", Color(color.r, color.g, color.b, 0.7), 40.0, 0.3, 1.6)
		var row := claim_row(get_parent())
		var name_at := at + Vector2(64.0, -10.0 - 15.0 * row)
		var title := Pages.title_of(page)
		# beside them, in their school's color
		FloatText.spawn(get_parent(), name_at, title, color.lightened(0.25), 1.15, NAME_LIFE)
		_draw_shape(page, color,
			name_at + Vector2(FloatText.width_of(title, 1.15) * 0.5 + GESTURE_GAP + GESTURE_SIZE * 0.5, 0.0))
		get_tree().create_timer(NAME_LIFE).timeout.connect(release_row.bind(get_parent(), row))
		Sfx.cue("page_pickup", "rustle", at, -8.0)
	_finish()


## The row a name takes beside the wizard: the first row that no name on screen is using, so names
## from two readings at once do not write over each other.
## When every row is busy the names share the top one. The row is given back when the name has gone
## (`release_row`).
static func claim_row(parent: Node) -> int:
	var used: Array = parent.get_meta(ROWS_META, [])
	var row := 0
	while row < NAME_ROWS and used.has(row):
		row += 1
	if row == NAME_ROWS:
		row = 0
	used.append(row)
	parent.set_meta(ROWS_META, used)
	return row


## Gives a row back, once its name has gone. The scene may be gone by then, and a freed object
## does not pass as a `Node` argument, so the parent is not typed: it is asked about first.
static func release_row(parent: Variant, row: int) -> void:
	if not is_instance_valid(parent):
		return
	var used: Array = parent.get_meta(ROWS_META, [])
	used.erase(row)
	parent.set_meta(ROWS_META, used)


## A small drawing of a spell's shape, beside its name, in the school's color: the same picture the
## spellbook shows, drawn once and faded with the name.
## A chant has no shape, so it gets none.
func _draw_shape(page: String, color: Color, at: Vector2) -> void:
	if not SpellData.spells.has(page):
		return
	var shape := GestureTemplates.preview_points(SpellData.spells[page].gesture)
	if shape.size() < 2:
		return
	var box := GestureTemplates.bounds(shape)
	var scale_to := GESTURE_SIZE / maxf(maxf(box.size.x, box.size.y), 1.0)
	var middle := box.get_center()
	var line := Line2D.new()
	for p in shape:
		line.add_point((p - middle) * scale_to)
	line.width = 2.0
	line.default_color = color.lightened(0.25)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.z_index = 50
	line.position = at
	line.add_to_group("page_shapes")  # (a check finds them here)
	get_parent().add_child(line)
	var fade := line.create_tween()
	# it rises with the name
	fade.tween_property(line, "position:y", at.y - 26.0,
		NAME_LIFE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade.parallel().tween_property(line, "modulate:a", 0.0, NAME_LIFE * 0.5).set_delay(NAME_LIFE * 0.5)
	fade.tween_callback(line.queue_free)


func _finish() -> void:
	_done += 1
	if _done >= pages.size():
		queue_free()
