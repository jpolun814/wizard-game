class_name GestureLibrary
extends RefCounted

## The example strokes the recognizer compares a drawing with, made ready once and shared by every
## caster. A shape's examples are:
##  - the pictures it is drawn from (GestureTemplates);
## - those pictures mirrored, turned or repeated, where a hand may draw it so ($Q does not turn a
## stroke itself);
## - strokes drawn by a person, in res://data/gestures (the $1 recognizer's XML format, written by
## an earlier tool).
## To make a shape read better, add drawings of it there.

const SAMPLES := "res://data/gestures"
# the examples made ready ahead of time by tools/bake_gestures.gd; made on the spot where it is
# missing
const BAKED := "res://data/gesture_clouds.bin"
const NEAR := 1.0  # $Q distance at which two examples score alike (1.0): the second is not kept
const SPACING := 2.0  # a picture's points are filled in as closely as a mouse would give them
const LINE_AT_END := ["vine", "pads", "oil", "sphere"]

## Shapes that read the same mirrored left to right.
const MIRRORED := ["circle", "pit", "stick", "icicles", "stalagmite", "spiral", "smoke", "flare",
	"wave", "geyser", "vine", "swell", "tornado", "bramble", "jaws", "pads", "oil",
	"mushroom", "eight", "crescent", "eclipse", "flame_wall", "pentagram", "shield", "lungs",
		"question",
		"earthquake", "feather", "hailstorm", "sphere", "cloud", "hairpin", "wings", "dome", "pin",
		"fireworks"]
## Shapes that may be drawn pointing any way: how many directions they are given in. A line looks
## the same both ways along it, so half a turn covers it.
const AIMED := {"flick": 16, "cone": 16, "arrow": 16, "circle_push": 16, "silence": 16,
	"fireworks": 16}
## Shapes that may be drawn tilted a little up or down.
const TILTED := ["swell", "hairpin", "wings"]

static var _baked_read := false
static var baked_from := 0  # the mark the saved file carries (see inputs)
static var _clouds := {}  # gesture -> Array of QRecognizer.Cloud
static var _recognizers := {}  # the gestures asked for -> QRecognizer
static var _drawn := {}  # gesture -> Array of PackedVector2Array, the person's strokes
static var _pictures := {}  # gesture -> a recognizer holding its book picture alone


## The name a gesture's examples are kept under. Every straight-line gesture is read as "flick" (see
## StrokeReader.settle): where and how it was drawn tells them apart, not its shape.
static func example_name(gesture: String) -> String:
	return "flick" if gesture in ["wall", "stone_wall", "flick_toward"] else gesture


## A recognizer holding the examples of these gestures.
static func recognizer(gestures: Array) -> QRecognizer:
	var wanted: Array[String] = []
	for gesture: String in gestures:
		var name := example_name(gesture)
		if not name in wanted:
			wanted.append(name)
	wanted.sort()
	var key := ",".join(wanted)
	if not _recognizers.has(key):
		_make(wanted)
		var out := QRecognizer.new()
		for name in wanted:
			out.add_clouds(_clouds[name])
		_recognizers[key] = out
	return _recognizers[key]


## How close a stroke is to any valid example of the gesture (including mirrored/rotated variants),
## from 0 to 1.
static func likeness(stroke: QRecognizer.Cloud, gesture: String) -> float:
	return _judge(example_name(gesture)).recognize_cloud(stroke).score


## Makes ready what `likeness` needs for these gestures, on the main thread: after it, `likeness`
## only looks up what is there, so a stroke read on a worker may ask it.
static func ready_likeness(gestures: Array) -> void:
	for gesture: String in gestures:
		_judge(example_name(gesture))


## A recognizer holding the examples of this one shape (its name as they are kept), made once.
static func _judge(gesture: String) -> QRecognizer:
	if not _pictures.has(gesture):
		_make([gesture])
		var judge := QRecognizer.new()
		if _clouds.has(gesture) and not _clouds[gesture].is_empty():
			judge.add_clouds(_clouds[gesture])
		else:
			var picture := GestureTemplates.preview_points(gesture)
			if picture.size() >= 2:
				judge.add_template(gesture, _filled(picture))
		_pictures[gesture] = judge
	return _pictures[gesture]


## Makes the examples of any of these shapes that are not ready yet, on all the processor's cores.
static func _make(gestures: Array[String]) -> void:
	_load_baked()
	if gestures.all(func(g: String) -> bool: return _clouds.has(g)):
		return
	_load_drawn()
	var shapes: Array = []  # [gesture, points]
	for gesture in gestures:
		if _clouds.has(gesture):
			continue
		_clouds[gesture] = []
		for points in _examples(gesture):
			shapes.append([gesture, points])
	if shapes.is_empty():
		return
	var made: Array = []
	made.resize(shapes.size())
	var one := func(i: int) -> void:
		made[i] = QRecognizer.make_cloud(shapes[i][0], shapes[i][1])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(one,
		shapes.size(), -1, true))  # (waited for: high priority)
	for i in shapes.size():
		if made[i] != null and not _has_near(_clouds[shapes[i][0]], made[i]):
			_clouds[shapes[i][0]].append(made[i])


## An example within a hair of one already held adds nothing but time (the leader algorithm of
## clustering: keep one of each cluster).
static func _has_near(held: Array, cloud: QRecognizer.Cloud) -> bool:
	for other: QRecognizer.Cloud in held:
		if QRecognizer._cloud_match(cloud, other, NEAR) < NEAR:
			return true
	return false


## Writes every shape's examples, made ready, to the file the game loads them from
## (FileAccess.store_var, compressed).
static func bake(gestures: Array[String]) -> void:
	_clouds.clear()
	_recognizers.clear()
	_baked_read = true  # make them afresh
	_make(gestures)
	var out := {}
	var made_from := inputs(gestures)
	for gesture: String in _clouds:
		var list: Array = []
		for cloud: QRecognizer.Cloud in _clouds[gesture]:
			list.append([cloud.points, cloud.cells, PackedByteArray(Array(cloud.lut))])
		out[gesture] = list
	var file := FileAccess.open_compressed(BAKED, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	file.store_var({"made_from": made_from, "clouds": out})


## A mark of all the strokes the examples of these gestures are made from, to tell whether the saved
## file is of them.
static func inputs(gestures: Array[String]) -> int:
	_load_drawn()
	var all: Array = []
	for gesture in gestures:
		all.append([gesture, _examples(gesture)])
	return hash(var_to_bytes(all))


## Every gesture a spell is drawn with, as the examples are kept (all straight lines as "flick").
static func all_gestures() -> Array[String]:
	var out: Array[String] = []
	for spell_name: String in SpellData.spells:
		var gesture: String = SpellData.spells[spell_name].gesture
		var name := example_name(gesture)
		if not name in out:
			out.append(name)
	out.sort()
	return out


static func _load_baked() -> void:
	if _baked_read:
		return
	_baked_read = true
	var file := FileAccess.open_compressed(BAKED, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return
	var saved: Dictionary = file.get_var()
	baked_from = saved["made_from"]
	var stored: Dictionary = saved["clouds"]
	for gesture: String in stored:
		var list: Array = []
		for row: Array in stored[gesture]:
			var cloud := QRecognizer.Cloud.new()
			cloud.name = gesture
			cloud.points = row[0]
			cloud.cells = row[1]
			cloud.place_cells()
			cloud.lut = PackedInt32Array(Array(row[2]))
			list.append(cloud)
		_clouds[gesture] = list


static func _examples(gesture: String) -> Array:
	var pictures: Array = []
	var templates := GestureTemplates.recognizer_templates()
	for template_name: String in templates:
		var meant: String = GestureTemplates.ALIASES.get(template_name, template_name)
		if (meant == "line" or meant == "flick") and gesture == "flick" or meant == gesture:
			pictures.append(templates[template_name])
	var preview := GestureTemplates.preview_points(gesture)
	if preview.size() >= 2:
		pictures.append(preview)
	# A row may have more or fewer spikes or icicles than the picture of it.
	if gesture == "icicles" or gesture == "stalagmite":
		var down := 1.0 if gesture == "icicles" else -1.0
		for count in [1, 3]:
			var row := PackedVector2Array([Vector2(0, -35.0 * down)])
			for k in count:
				row.append(Vector2(40.0 * k + 20.0, 35.0 * down))
				row.append(Vector2(40.0 * k + 40.0, -35.0 * down))
			pictures.append(row)
	pictures.append_array(_sizes(gesture, preview))
	var out: Array = []
	for picture: PackedVector2Array in pictures:
		var ways: Array = [picture]
		if gesture in MIRRORED:
			ways.append(Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO) * picture)
		for way: PackedVector2Array in ways:
			if AIMED.has(gesture):
				var around := PI if gesture == "flick" else TAU
				for k: int in AIMED[gesture]:
					out.append(_filled(Transform2D(around * k / AIMED[gesture], Vector2.ZERO) * way))
			elif gesture in TILTED:  # a wave, a throw or a swarm may be aimed up a slope or down it
				for tilt in [-45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0]:
					out.append(_filled(Transform2D(deg_to_rad(tilt), Vector2.ZERO) * way))
			else:
				out.append(_filled(way))
	out.append_array(_drawn.get(gesture, []))
	return out


## The same shape with the part whose size is the drawer's choice drawn at other sizes. $Q takes no
## account of a shape's overall size, but a longer
## line on the same leaf, or a wider breath, is to it a different shape.
static func _sizes(gesture: String, preview: PackedVector2Array) -> Array:
	var out: Array = []
	# the straight line a shape ends with is as long as wanted: the vine as tall as the climb, the
	# pads' line as wide as the water
	if gesture in LINE_AT_END:
		var corners := StrokeMeasure.corners(preview,
			GestureTemplates.bounds(preview).size.length() * StrokeReader.CORNER_SHARE)
		var join := corners[-2]
		for times: float in [0.5, 0.7, 1.5, 2.0, 2.7, 3.5]:
			var other := preview.duplicate()
			for i in range(join + 1, other.size()):
				other[i] = preview[join] + (preview[i] - preview[join]) * times
			out.append(other)
	if gesture == "flame_wall":  # as wide as the wall wanted
		for times: float in [0.5, 1.7, 2.5, 3.5]:
			out.append(Transform2D(Vector2(times, 0), Vector2(0, 1), Vector2.ZERO) * preview)
	if gesture == "bramble":  # two to five teeth, low or tall
		for teeth in [2, 3, 4, 5]:
			for high: float in [14.0, 22.0, 36.0, 55.0]:
				out.append(GestureTemplates.sawtooth(teeth, 40.0, high))
	# a narrow breath or a wide one, its two sides not always as long as each other
	if gesture == "cone":
		for half: float in [18.0, 28.0, 45.0, 58.0]:
			for short: float in [0.65, 1.0]:
				out.append(PackedVector2Array([Vector2.from_angle(deg_to_rad(-half)) * 100.0, Vector2.ZERO,
					Vector2.from_angle(deg_to_rad(half)) * 100.0 * short]))
	if not AIMED.has(gesture):  # any shape may be drawn wider or narrower than its picture
		for times: float in [0.75, 1.35, 1.7]:
			out.append(Transform2D(Vector2(times, 0), Vector2(0, 1), Vector2.ZERO) * preview)
	return out


static func _filled(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var steps := maxi(1, roundi(points[i].distance_to(points[i + 1]) / SPACING))
		for k in steps:
			out.append(points[i].lerp(points[i + 1], float(k) / steps))
	out.append(points[points.size() - 1])
	return out


static func _load_drawn() -> void:
	if not _drawn.is_empty():
		return
	var names := Array(DirAccess.get_files_at(SAMPLES))
	names.sort()  # the same order on every machine
	var xml := XMLParser.new()
	for name: String in names:
		if not name.ends_with(".xml") or xml.open(SAMPLES + "/" + name) != OK:
			continue
		var gesture := ""
		var points := PackedVector2Array()
		while xml.read() == OK:
			if xml.get_node_type() != XMLParser.NODE_ELEMENT:
				continue
			if xml.get_node_name() == "Gesture":
				gesture = xml.get_named_attribute_value("Name")
			elif xml.get_node_name() == "Point":
				points.append(Vector2(float(xml.get_named_attribute_value("X")),
					float(xml.get_named_attribute_value("Y"))))
		gesture = example_name(gesture)
		if not _drawn.has(gesture):
			_drawn[gesture] = []
		_drawn[gesture].append(points)
