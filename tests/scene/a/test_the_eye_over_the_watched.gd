extends CreatureStage

## On the dedicated server the little eye over a scried wizard is on a person's screen exactly while
## that wizard is watched and the person is told of them, whichever of the two changes.

const WATCHER := 2
const OTHER := 3
const SECOND := 4

var _reveal: RevealNet
var _interest: Interest
var _marked: Wizard
var _persons := []
var _shown := {}  # peer -> {wizard name: true}: what each person's screen has been left with


func before_each() -> void:
	super()
	_reveal = _lab.reveal
	_reveal._eyes_up.clear()
	_marked = _wizard(Vector2(100.0, 0.0))
	_interest = Interest.new()
	_interest.active = true
	_interest.scry = {}
	_interest.seen = {WATCHER: {}, OTHER: {}, SECOND: {}}
	_persons = [WATCHER, OTHER, SECOND]
	_shown = {}


func after_each() -> void:
	_marked.free()
	await super()


## One gap of the server: what it says to whom, taken in as their screens take it.
func _gap() -> void:
	for message: Array in _reveal.eye_marks(_interest, _persons):
		var on_screen: Dictionary = _shown.get_or_add(message[0], {})
		if message[2]:
			on_screen[message[1]] = true
		else:
			on_screen.erase(message[1])


func _sees_eye(peer: int) -> bool:
	return (_shown.get(peer, {}) as Dictionary).has(String(_marked.name))


func _told_of_marked(peer: int, told: bool) -> void:
	if told:
		_interest.seen[peer][String(_marked.name)] = true
	else:
		_interest.seen[peer].erase(String(_marked.name))


func _watch(peer: int, watching: bool) -> void:
	if watching:
		_interest.scry[peer] = String(_marked.name)
	else:
		_interest.scry.erase(peer)


func test_someone_who_comes_near_later_sees_the_eye() -> void:
	_watch(WATCHER, true)
	_gap()
	assert_false(_sees_eye(OTHER), "not told of them yet")
	_told_of_marked(OTHER, true)
	_gap()
	assert_true(_sees_eye(OTHER))
	assert_false(_sees_eye(WATCHER), "no eye for one's own watching")


func test_someone_who_left_before_the_scrying_ended_keeps_no_eye() -> void:
	_told_of_marked(OTHER, true)
	_watch(WATCHER, true)
	_gap()
	assert_true(_sees_eye(OTHER))
	_told_of_marked(OTHER, false)
	_gap()
	_watch(WATCHER, false)
	_gap()
	_told_of_marked(OTHER, true)
	_gap()
	assert_false(_sees_eye(OTHER))


func test_the_eye_is_there_again_for_someone_who_comes_back() -> void:
	_told_of_marked(OTHER, true)
	_watch(WATCHER, true)
	_gap()
	_told_of_marked(OTHER, false)
	_gap()
	_told_of_marked(OTHER, true)
	_gap()
	assert_true(_sees_eye(OTHER))


func test_the_eye_stays_while_anyone_else_still_watches() -> void:
	_told_of_marked(OTHER, true)
	_watch(WATCHER, true)
	_watch(SECOND, true)
	_gap()
	_watch(SECOND, false)
	_gap()
	assert_true(_sees_eye(OTHER))
	_watch(WATCHER, false)
	_gap()
	assert_false(_sees_eye(OTHER))


func test_someone_who_left_the_scene_is_told_again() -> void:
	_told_of_marked(OTHER, true)
	_watch(WATCHER, true)
	_gap()
	_persons = [WATCHER, SECOND]
	_gap()
	_shown.erase(OTHER)  # (their next scene is made anew)
	_persons = [WATCHER, OTHER, SECOND]
	_gap()
	assert_true(_sees_eye(OTHER))


func test_an_eye_put_up_again_in_the_frame_it_came_down_stays() -> void:
	var named := String(_marked.name)
	_lab.rituals.show_eye(named, true)
	_lab.rituals.show_eye(named, false)
	_lab.rituals.show_eye(named, true)
	await wait_physics_frames(2)
	assert_not_null(_marked.get_node_or_null("EyeMark"))
