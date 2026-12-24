class_name UiPush
extends RefCounted

## One answer for every screen that acts on a press: a stick sends an event every time it moves, and
## each one past the dead zone answers `is_action_pressed`, so one push would otherwise act several
## times.


## True for the event that began a press of `action`.
static func began(event: InputEvent, action: StringName) -> bool:
	return (event.is_action_pressed(action)
		and Input.is_action_just_pressed_by_event(action, event))
