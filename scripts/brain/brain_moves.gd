class_name BrainMoves
extends RefCounted

## How long each step of a move is waited on, how often each kind of move comes off, and how long a
## hold-up lasts. Nothing here is typed in or read from a file: where nothing is known, nothing
## is made up either.
##   waits    the universal restart sequence of Luby, Sinclair and Zuckerman (1993):
## 1, 1, 2, 1, 1, 2, 4, ... times how long the step was expected to take
##   success  even odds (Laplace's rule of succession with nothing seen); walking always comes off
##   held     as long again as it has lasted (an assumption, with no number in it)


## The i-th term (from 1) of the universal restart sequence.
static func universal(i: int) -> int:
	var k := 1
	while (1 << k) - 1 < i:
		k += 1
	return 1 << (k - 1) if i == (1 << k) - 1 else universal(i - (1 << (k - 1)) + 1)


## Seconds a step is waited on before it is given up and thought about again. `expected` is how long
## it was thought to take, and `given_up` how many times this one has been given up already.
static func wait(_step: String, expected: float, given_up: int) -> float:
	return expected * universal(given_up + 1)


## The share of tries of a kind of move that come off.
static func success(move: String) -> float:
	if move == "walk":
		return 1.0
	return 0.5


## How much longer a hold-up that has lasted this long is expected to last.
static func held_left(lasted: float) -> float:
	return maxf(lasted, 0.0)
