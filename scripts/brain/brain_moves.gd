class_name BrainMoves
extends RefCounted

## How long each step of a move is waited on, how often each kind of move comes off, and how long a hold-up lasts. Where recorded matches say (written by
## tools/estimate_moves.py into data/ai/moves.json, which says how each figure is worked out), that is used. Where they say nothing, nothing is made up:
##   waits    the universal restart sequence of Luby, Sinclair and Zuckerman (1993): 1, 1, 2, 1, 1, 2, 4, ... times how long the step was expected to take
##   success  even odds (Laplace's rule of succession with nothing seen)
##   held     as long again as it has lasted (an assumption, with no number in it)

const FILE := "res://data/ai/moves.json"

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = {"waits": {}, "success": {}, "held": []}
		if FileAccess.file_exists(FILE):
			_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## The i-th term (from 1) of the universal restart sequence.
static func universal(i: int) -> int:
	var k := 1
	while (1 << k) - 1 < i:
		k += 1
	return 1 << (k - 1) if i == (1 << k) - 1 else universal(i - (1 << (k - 1)) + 1)


## Seconds a step is waited on before it is given up and thought about again. `expected` is how long it was thought to take, and `given_up` how many times
## this one has been given up already.
static func wait(step: String, expected: float, given_up: int) -> float:
	if data()["waits"].has(step):
		return float(data()["waits"][step])
	return expected * universal(given_up + 1)


## The share of tries of a kind of move that come off; for a jump of a known size, what recorded jumps of that size did (a logistic fit on columns across and
## rows up).
static func success(move: String, across := -1, up := 0) -> float:
	if move == "walk":
		return 1.0
	var fit: Array = data().get("jump_fit", [])
	if move == "jump" and across >= 0 and fit.size() == 3:
		return 1.0 / (1.0 + exp(-(float(fit[0]) + float(fit[1]) * across + float(fit[2]) * up)))
	return float(data()["success"].get(move, 0.5))


## How much longer a hold-up that has lasted this long is expected to last.
static func held_left(lasted: float) -> float:
	var table: Array = data()["held"]
	if lasted <= 0.0:
		return 0.0
	if table.is_empty():
		return lasted
	for k in range(1, table.size()):
		if lasted <= float(table[k][0]):
			return lerpf(float(table[k - 1][1]), float(table[k][1]), inverse_lerp(float(table[k - 1][0]), float(table[k][0]), lasted))
	return float(table[-1][1])
