class_name Loading
extends Control

## Shown while the world builds, which takes a few seconds and stops the window drawing: the screen
## is drawn first, then the world is loaded, so the wait shows the seed's incantation framed inside
## a counter-rotating astrolabe spell circle instead of a blank window.

const WORLD := "res://scenes/world.tscn"
const SCREEN := "res://scenes/loading.tscn"
const AETHER := Color(0.57, 0.73, 1.0)
const GOLD := Color(1.0, 0.88, 0.57)

var host: MatchHost  # what shows the scene, and carries a match from scene to scene (see MatchHost)
var _astrolabe: Control
var _clock := 0.0
var _quiet := false


func _ready() -> void:
	if host.state.quiet_loading:
		host.state.quiet_loading = false
		_quiet = true
		$Box.hide()
		$Dark.color = Color.BLACK
	else:
		_astrolabe = Control.new()
		_astrolabe.set_anchors_preset(Control.PRESET_FULL_RECT)
		_astrolabe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_astrolabe.draw.connect(_draw_astrolabe)
		add_child(_astrolabe)
		move_child(_astrolabe, $Box.get_index())
	var words: Label = $Box/Words
	words.text = Incantation.words_for(host.state.next_seed) if host.state.next_seed >= 0 else ""
	# two frames, so the screen is on the display before the world blocks it
	await get_tree().process_frame
	await get_tree().process_frame
	host.go(WORLD)


func _process(delta: float) -> void:
	if _quiet or _astrolabe == null:
		return
	_clock += delta
	_astrolabe.queue_redraw()


func _draw_astrolabe() -> void:
	var center := _astrolabe.size * 0.5
	var phase := _clock * 0.9
	# Soft luminous bloom behind the seed incantation.
	_astrolabe.draw_circle(center, 118.0, Color(AETHER, 0.07))
	_astrolabe.draw_circle(center, 74.0, Color(AETHER, 0.08))
	# Outer dashed cyan-violet astrolabe ring (12 arcs, clockwise).
	var outer_r := 126.0
	var outer_span := deg_to_rad(18.0)
	for seg in 12:
		var ang0 := phase + float(seg) * TAU / 12.0
		_astrolabe.draw_arc(center, outer_r, ang0, ang0 + outer_span, 10, Color(AETHER, 0.82), 2.0)
	# Inner dashed warm-gold sigil ring (6 arcs, counter-clockwise).
	var inner_r := 94.0
	var inner_span := deg_to_rad(36.0)
	for seg in 6:
		var ang0 := -phase * 1.4 + float(seg) * TAU / 6.0
		_astrolabe.draw_arc(center, inner_r, ang0, ang0 + inner_span, 12, Color(GOLD, 0.72), 2.0)
	# Four orbiting diamond compass pips along the outer ring.
	for k in 4:
		var ang := phase * 0.5 + float(k) * PI * 0.5
		var pos := center + Vector2(cos(ang), sin(ang)) * outer_r
		_draw_star(pos, 7.5, 2.4, Color(0.95, 0.97, 1.0, 0.94))
	# Ten gently rising star motes around the spell circle.
	for i in 10:
		var life := fposmod(_clock * 0.45 + float(i) * 0.17, 1.0)
		var x_off := (fmod(float(i) * 0.37, 1.0) - 0.5) * 320.0
		var pos := center + Vector2(x_off, 145.0 - life * 290.0)
		var alpha := sin(life * PI) * 0.65
		if alpha > 0.05:
			_draw_star(pos, 4.2, 1.4, Color(AETHER, alpha))


func _draw_star(center: Vector2, r_out: float, r_in: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var ang := -PI * 0.5 + float(i) * PI * 0.25
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(ang) * r, sin(ang) * r))
	_astrolabe.draw_colored_polygon(pts, fill)
