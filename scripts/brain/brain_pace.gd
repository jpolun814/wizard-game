class_name BrainPace
extends RefCounted

## How an AI wizard reckons the walking of its own body (#416): at the pace it has now while the
## states on it last, and at what is left of that pace as each ends, so that a slow or a haste about
## to end is not taken to last a long walk. The one place for that sum. Pure data, made from its own
## row of the picture, so a plan being thought out may hold it.

var _ends := PackedFloat32Array()  # when each stretch of one pace ends, seconds from now
var _paces := PackedFloat32Array()  # the pace in each, the last with no end
var _left := {}                     # state -> seconds it still has to run


## From a body as `BrainPicture.body_of` gives one. Its stamina is taken to stay as it is (a walk
## gives none back), or, `rested`, as of one who waits for it before going on: at the take-off of a
## leap.
static func of(body: Dictionary, rested := false) -> BrainPace:
	var out := BrainPace.new()
	out._left = body["left"]
	var has_stamina := rested or float(body["stamina"]) > 0.0
	var turns: Array[float] = [0.0]
	for state: String in out._left:
		var left := float(out._left[state])
		if left > 0.0 and left < INF and BodyStates.TABLE.get(state, {}).has("pace"):
			turns.append(left)
	turns.sort()
	for k in turns.size():
		out._ends.append(turns[k + 1] if k + 1 < turns.size() else INF)
		out._paces.append(BodyStates.walking(has_stamina,
			func(state: String) -> bool: return BrainPicture.shows_on(state, body, turns[k])))
	return out


## One pace that nothing changes.
static func steady(pace: float) -> BrainPace:
	var out := BrainPace.new()
	out._ends.append(INF)
	out._paces.append(pace)
	return out


## Whether the pace is one now and another later.
func changes() -> bool:
	return _ends.size() > 1


## The pace it walks at, so many seconds from now.
func at(time := 0.0) -> float:
	var k := 0
	while time >= _ends[k]:
		k += 1
	return _paces[k]


## Whether a state is still on it, so many seconds from now.
func has(state: String, time := 0.0) -> bool:
	return float(_left.get(state, 0.0)) > time


## Seconds it takes to walk so many pixels, setting out so many seconds from now.
func seconds(far: float, from := 0.0) -> float:
	var t := from
	var togo := far
	for k in _ends.size():
		if t >= _ends[k]:
			continue
		var room := (_ends[k] - t) * _paces[k]
		if togo <= room:
			return t + togo / _paces[k] - from
		togo -= room
		t = _ends[k]
	return t - from


## Pixels it walks in so many seconds.
func covered(long: float, from := 0.0) -> float:
	var t := from
	var until := from + long
	var far := 0.0
	for k in _ends.size():
		if t >= _ends[k]:
			continue
		var stop := minf(_ends[k], until)
		far += (stop - t) * _paces[k]
		t = stop
		if t >= until:
			break
	return far
