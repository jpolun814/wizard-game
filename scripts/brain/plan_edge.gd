class_name PlanEdge
extends RefCounted

## What a spell does from a place: where it leads, how long and at what price. The same for every
## wizard, so kept on the map.
var to := Vector2i.ZERO
var body: MoveBody
var leg: PlanLeg
var seconds := 0.0
var spent := 0.0
