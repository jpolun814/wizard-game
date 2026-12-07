class_name PlanPlace
extends RefCounted

## A place the search has come to.
var key := 0
var tile := Vector2i.ZERO
var body: MoveBody             # where it hangs, or nothing when it stands
var buffs := 0                 # which of the states it can put on itself it wears, as bits
var left := Wizard.MAX_STAMINA # stamina in hand
var price := 0.0
var hurt := 0.0                # the harm taken so far
var clock := 0.0               # seconds gone by (a state wears off by these)
var ends := PackedFloat32Array()
var parent: PlanPlace
var leg: PlanLeg
var done := false
