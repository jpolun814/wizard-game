class_name NetRatings
extends RefCounted

## Server-side player rating helpers for computing each match's AI level from the average rating
## of everyone in the room (#358). Ratings are never trusted from remote clients (#352); until
## persistent server accounts exist, unrated peers default to `server_ai_level()`.


## The AI level the dedicated server uses for unrated players (set by the admin via WIZARD_AI_LEVEL,
## defaulting to BrainLevel.DEFAULT; #352).
static func server_ai_level() -> int:
	var named := OS.get_environment("WIZARD_AI_LEVEL")
	return clampi(named.to_int(), 1, BrainLevel.LEVELS) if named != "" else BrainLevel.DEFAULT


## Server-side rating for a connected peer, clamped to `[1, BrainLevel.LEVELS]`.
static func rating_of(connections: Dictionary, peer: int) -> float:
	if connections.has(peer) and (connections[peer] as Dictionary).has("rating"):
		return clampf(float(connections[peer]["rating"]), 1.0, float(BrainLevel.LEVELS))
	return float(server_ai_level())


## Computes the match AI level from the average server-side rating of the given peers (#358).
static func match_ai_level(connections: Dictionary, peers: Array) -> int:
	var count := 0
	var total := 0.0
	for peer in peers:
		if int(peer) > 0:
			total += rating_of(connections, int(peer))
			count += 1
	if count == 0:
		return server_ai_level()
	return clampi(roundi(total / float(count)), 1, BrainLevel.LEVELS)
