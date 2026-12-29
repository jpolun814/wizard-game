class_name NetInterp
extends RefCounted

## Client-side entity interpolation buffer for remote wizards (#475 Phase C).
## Holds recent timestamped snapshot entries per wizard and interpolates positions
## at render time (delayed by NetSnapshot.DELAY_TICKS = ~100 ms / 2 snapshot intervals).

const MAX_SAMPLES := 16
const RESET_GAP_TICKS := 15  # 250 ms gap (e.g. re-entering sight) snaps instead of lerping

var _samples: Array[Dictionary] = []  # [{"tick": int, "body": Dictionary}] sorted by tick


## Clears all buffered samples (used when a wizard leaves visibility or teleports).
func clear() -> void:
	_samples.clear()


## True when no samples have been received yet.
func is_empty() -> bool:
	return _samples.is_empty()


## Adds a new snapshot sample for `tick`. Out-of-order samples are ignored.
## A long visibility gap or teleport jump resets the buffer so the wizard snaps cleanly.
func push(tick: int, body: Dictionary) -> void:
	if not _samples.is_empty():
		var last: Dictionary = _samples[_samples.size() - 1]
		var last_tick: int = last["tick"]
		if tick <= last_tick:
			return
		var last_pos: Vector2 = last["body"]["pos"]
		var new_pos: Vector2 = body["pos"]
		if (tick - last_tick > RESET_GAP_TICKS
				or last_pos.distance_to(new_pos) > Wizard.SNAP):
			_samples.clear()
	_samples.append({"tick": tick, "body": body})
	while _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


## Returns the interpolated body dictionary for `render_tick`, or `{}` when empty.
## Positions and velocities interpolate linearly between the bracketing samples;
## discrete fields (facing, anim, marks, states, etc.) come from the earlier sample
## unless `render_tick` is at or past the newest sample.
func sample(render_tick: float) -> Dictionary:
	if _samples.is_empty():
		return {}
	if _samples.size() == 1 or render_tick <= float(_samples[0]["tick"]):
		return _samples[0]["body"]
	var last_idx := _samples.size() - 1
	if render_tick >= float(_samples[last_idx]["tick"]):
		return _samples[last_idx]["body"]
	for i in range(last_idx):
		var a: Dictionary = _samples[i]
		var b: Dictionary = _samples[i + 1]
		var ta := float(a["tick"])
		var tb := float(b["tick"])
		if render_tick >= ta and render_tick <= tb:
			var ba: Dictionary = a["body"]
			var bb: Dictionary = b["body"]
			var pa: Vector2 = ba["pos"]
			var pb: Vector2 = bb["pos"]
			if pa.distance_to(pb) > Wizard.SNAP:
				return bb
			var t := clampf((render_tick - ta) / maxf(tb - ta, 0.001), 0.0, 1.0)
			var va: Vector2 = ba["vel"]
			var vb: Vector2 = bb["vel"]
			var out: Dictionary = (bb if t >= 1.0 else ba).duplicate()
			out["pos"] = pa.lerp(pb, t)
			out["vel"] = va.lerp(vb, t)
			return out
	return _samples[last_idx]["body"]
