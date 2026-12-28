class_name StrokeReader
extends RefCounted

## Reads a stroke that has been drawn: $Q (QRecognizer) says which shape it is, what the arena needs
## to place the effect is measured from it
## (StrokeMeasure), and a straight stroke is settled by the game's own rules (a flick, a wall or a
## pull by the button). Nothing here casts: the caster
## does that from the reading.

const UPRIGHT_DEG := 20.0
# how far from straight counts as a corner, as a share of the stroke's size
const CORNER_SHARE := 0.05
# a cone opening this steeply upward is an icicle's V, on buttons that have both
const V_UPRIGHT := 0.8


var wall_tolerance_deg := UPRIGHT_DEG  # straight strokes this close to vertical are walls
# the stroke this reader last made ready: it is read, then judged against its picture, and each is
# asked of the same cloud
var _last_points := PackedVector2Array()
var _last_cloud: QRecognizer.Cloud


## The stroke made ready to be compared, made once for as long as the same stroke is asked about. It
## is this reader's own (one caster's), never shared with another's.
func cloud_of(points: PackedVector2Array) -> QRecognizer.Cloud:
	if _last_cloud == null or points != _last_points:
		_last_points = points.duplicate()
		_last_cloud = QRecognizer.make_cloud("", points, false)
	return _last_cloud


## How close a stroke is to the spell's picture in the book, from 0 to 1.
func likeness(points: PackedVector2Array, gesture: String) -> float:
	return GestureLibrary.likeness(cloud_of(points), gesture)


## The whole read of a stroke (points relative to where it began) drawn with the buttons whose
## spells are `options`.
func read(relative: PackedVector2Array, origin: Vector2, options: Dictionary) -> StrokeReading:
	var result := (GestureLibrary.recognizer(options.keys()).recognize_cloud(cloud_of(relative))
			if not options.is_empty() else {"name": "", "score": 0.0})
	var reading := StrokeReading.new(result.name, result.score)
	if reading.gesture == "cone" and options.has("icicles") and _is_v(relative):
		reading.gesture = "icicles"
	elif reading.gesture == "cone" and options.has("flame_wall") and _is_across_and_up(relative):
		reading.gesture = "flame_wall"
	if reading.gesture != "":
		_measure(reading, relative, origin)
	return reading


## A V with its point down: a cone whose mouth is above its tip.
func _is_v(relative: PackedVector2Array) -> bool:
	var tip := relative[maxi(StrokeMeasure.corner(relative), 0)]
	return sin(((relative[0] + relative[relative.size() - 1]) * 0.5 - tip).angle()) < -V_UPRIGHT


## A level leg and then an upright leg going up: Firewall's shape, which $Q reads as a wide cone.
func _is_across_and_up(relative: PackedVector2Array) -> bool:
	var corner := maxi(StrokeMeasure.corner(relative), 0)
	var across := relative[corner] - relative[0]
	var up := relative[relative.size() - 1] - relative[corner]
	var tol := sin(deg_to_rad(UPRIGHT_DEG))
	return (across.length_squared() > 0.0 and up.y < 0.0
		and absf(sin(across.angle())) <= tol and absf(cos(up.angle())) <= tol)


## What the arena needs for this shape, put in the reading's `info`.
func _measure(reading: StrokeReading, relative: PackedVector2Array, origin: Vector2) -> void:
	var box := GestureTemplates.bounds(relative)
	var last := relative.size() - 1
	var info := reading.info
	match reading.gesture:
		"circle":
			info["radius"] = (box.size.x + box.size.y) * 0.25
		"spiral":
			info["radius"] = (box.size.x + box.size.y) * 0.25
			info["center"] = origin + box.get_center()
		"cone":  # the tip is the one corner; the mouth is between the two ends
			var tip := relative[maxi(StrokeMeasure.corner(relative), 0)]
			info["aim"] = ((relative[0] + relative[last]) * 0.5 - tip).angle()
			info["spread"] = absf(angle_difference((relative[0] - tip).angle(),
				(relative[last] - tip).angle()))
			info["reach"] = relative[0].distance_to(tip) + tip.distance_to(relative[last])
		"flame_wall":  # across, then up
			info["line"] = StrokeMeasure.to_world(PackedVector2Array([relative[0],
				relative[maxi(StrokeMeasure.corner(relative), 0)], relative[last]]), origin)
		# a level line at the height the stroke ends, as wide as from where it began to there
		"pads", "oil":
			info["line"] = StrokeMeasure.to_world(PackedVector2Array([Vector2(relative[0].x,
				relative[last].y), relative[last]]), origin)
		"hailstorm":  # the cloud runs from the ring's side to the bend where the hail begins to fall
			var bend := relative[_corners(relative, box)[-2]]
			var side := box.position.x if bend.x > box.get_center().x else box.end.x
			info["line"] = StrokeMeasure.to_world(PackedVector2Array([Vector2(side, bend.y), bend]), origin)
		"snowfall":  # the level line is the last straight run
			info["line"] = StrokeMeasure.to_world(relative.slice(_corners(relative, box)[-2]), origin)
		"fireworks":  # the star at the end of the line marks where the rocket bursts
			info["center"] = origin + _end_cluster(relative, box)
		"swell":
			info["aim"] = 0.0 if relative[last].x >= relative[0].x else PI
		"smoke", "wave", "tornado", "bramble", "cloud", "pit":
			info["line"] = StrokeMeasure.to_world(relative, origin)
		"icicles", "stalagmite":  # each V (a tip below its neighbors, or above them) is one
			var corners := _corners(relative, box)
			var down := 1.0 if reading.gesture == "icicles" else -1.0
			for k in range(1, corners.size() - 1):
				var before := relative[corners[k - 1]]
				var tip := relative[corners[k]]
				var after := relative[corners[k + 1]]
				if (tip.y - before.y) * down > 0.0 and (tip.y - after.y) * down > 0.0:
					info["shapes"].append(StrokeMeasure.to_world(PackedVector2Array([before, tip, after]), origin))
			info["pieces"] = maxi(info["shapes"].size(), 1)


## The middle of what was drawn about where the stroke ends.
func _end_cluster(relative: PackedVector2Array, box: Rect2) -> Vector2:
	var last := relative[relative.size() - 1]
	var near := box.size.length() * 0.3
	var sum := Vector2.ZERO
	var count := 0
	for k in relative.size() - 1:
		var steps := maxi(1, int(relative[k].distance_to(relative[k + 1]) / 4.0))
		for i in steps:
			var at := relative[k].lerp(relative[k + 1], float(i) / steps)
			if at.distance_to(last) < near:
				sum += at
				count += 1
	return sum / count if count > 0 else last


func _corners(relative: PackedVector2Array, box: Rect2) -> PackedInt32Array:
	return StrokeMeasure.corners(relative, box.size.length() * CORNER_SHARE)


## A straight stroke can mean a wall (vertical), a pull (toward the character), a raised slab (begun
## on the ground) or a plain flick, by the button.
## `stroke` is the stroke in the world, `anchor` where the caster's character is and `on_ground`
## says whether a world point is solid ground.
func settle(reading: StrokeReading, relative: PackedVector2Array, options: Dictionary,
	stroke: PackedVector2Array, anchor: Vector2, on_ground: Callable) -> void:
	if reading.gesture != "flick":
		return
	reading.gesture = straight_means(options, relative[relative.size() - 1] - relative[0], stroke[0],
		anchor, wall_tolerance_deg)
	if (reading.gesture == "flick" and options.has("stone_wall") and on_ground.is_valid()
			and on_ground.call(stroke[0])):
		reading.gesture = "stone_wall"


## The gesture a straight stroke is on these buttons: close to upright it is a wall, where they have
## one, and toward the character (it starts far and finishes near) a pull,
## where they have that. So how steeply a flick may be drawn is a thing of its buttons, not of its
## spell.
static func straight_means(options: Dictionary, along: Vector2, from: Vector2, anchor: Vector2,
	upright_deg := UPRIGHT_DEG) -> String:
	if options.has("wall") and absf(cos(along.angle())) <= sin(deg_to_rad(upright_deg)):
		return "wall"
	if options.has("flick_toward") and along.dot(anchor - from) > 0.0:
		return "flick_toward"
	return "flick"
