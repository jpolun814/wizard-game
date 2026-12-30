class_name NetLagSim
extends RefCounted

## Deterministic simulated latency and packet-loss queue for testing movement prediction,
## reconciliation, cast rejection, and abuse limits under 50-150 ms RTT and 5% loss without flaky
## wall-clock timers (`#475 Phase E`). Uses an explicit seed so every run is reproducible.

var lag_ms := 100
var loss_rate := 0.05
var dropped := 0
var sent := 0
var _rng := RandomNumberGenerator.new()
var _queue: Array[Dictionary] = []  # {"deliver_at": int, "payload": Variant}


func _init(seed_value := 1337, p_lag_ms := 100, p_loss_rate := 0.05) -> void:
	_rng.seed = seed_value
	lag_ms = maxi(p_lag_ms, 0)
	loss_rate = clampf(p_loss_rate, 0.0, 1.0)


## Enqueues a packet at `now_ms`. Deterministically drops it at `loss_rate`; otherwise schedules
## delivery at `now_ms + lag_ms`.
func send(payload: Variant, now_ms: int) -> void:
	sent += 1
	if loss_rate > 0.0 and _rng.randf() < loss_rate:
		dropped += 1
		return
	_queue.append({"deliver_at": now_ms + lag_ms, "payload": payload})


## Pops and returns all packets whose delivery time is `<= now_ms`, in arrival order.
func poll(now_ms: int) -> Array:
	var ready: Array = []
	var keep: Array[Dictionary] = []
	for entry: Dictionary in _queue:
		if int(entry["deliver_at"]) <= now_ms:
			ready.append(entry["payload"])
		else:
			keep.append(entry)
	_queue = keep
	return ready


## Number of packets still in flight.
func pending() -> int:
	return _queue.size()
