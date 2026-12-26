class_name PlanLeg
extends RefCounted

## A step of the way that was found.
# "walk", "jump" (Walkways' own moves), or "fly": what it casts, and which way it holds
var kind := ""
var to := Vector2i.ZERO        # the tile it ends on, or hangs in
var hangs := false
# {"spell", "level" (the caster's, of that spell), "way" (a unit vector, of a stroke),
# "far" (its length), "at" (where from), "when" (seconds into the leg)}
var casts: Array[Dictionary] = []
var holds: Array[Dictionary] = []   # {"dir", "from" (seconds into the leg)}
var seconds := 0.0
# the walking pace a flight was worked out at (0 where the leg is no flight): a body slower than
# that does not come down where it says
var pace := 0.0
var hurt := 0.0                # the harm it reckons to take on it
# the stamina and maximum stamina it takes, its casts at the size they are drawn
var spent := 0.0
var chancy := false            # where it goes is partly chance
var undoes: Object             # what in the way it puts an end to, where that is the leg
var point := Vector2.ZERO      # and where it is struck
