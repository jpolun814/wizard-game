class_name NetJoin
extends RefCounted

## The rules a connection meets before the server lets it in: the protocol number both sides must
## share, and the hidden id the server gives each connection. Kept apart from Net so the rules can
## be read and checked on their own (docs/handoff/29_authoritative_server.md, Stage 3, Slice 2).

## Bump when a message changes shape. A game with another number is refused at the door, with a
## clear "update the game", instead of failing part way through a match.
## 2 (2026-12-11): a wizard's replicated properties (stamina left out) and the snapshot's lists
## changed with Stage 4; the release built from the commit before it joined a server that has them
## and froze, so it must be refused at the door.
## 3 (2026-12-23): a blow from another machine says its school, its throw, how long it sticks and
## who struck (Wizard._struck_elsewhere); an older build has no such message and feels no blow.
## 4 (2026-12-23): blows on creatures say the same (Mob._struck_elsewhere), a wizard shares its
## veil, and "gone" in place of "visible", and the snapshot has "untouchable".
## 5 (2026-12-23): a world is told when the match was decided in it (World._stay_here); an older
## build has no such message, and Godot numbers a node's messages by all it has.
## 6 (2026-12-24): a world is told when to go on to the next (World._give_way), which each machine
## counted before; the server's word that a stroke came to nothing says which tick's (Arena.told);
## whoever struck a body another machine drives is told what the blow took
## (Wizard._struck_one_elsewhere); what spells leave standing is told of through ThingNet, a new
## node of every arena; a creature's machine tells when it stomps and when it falls out of the
## world (Mob._stomped, Mob._fell_out).
## 7 (2026-12-24): one seed makes another world than it did (where the ramps of the underground have
## their landings, and where the scenery, pages and creatures stand on ground that was smoothed), so
## an older build would stand in a different one; a punch on a creature is told to the machine that
## drives it (Mob._struck_by_a_punch); a double click is on the input record (`tapped`);
## the dedicated server tells a person what they dealt and took (Wizard._dealt_a_blow,
## _took_a_blow).
## 8 (2026-12-24): the input record says when the chant box or the menu took the hands
## (`hands_taken`), which an older server refuses; whoever comes in late is told the pits dug
## before (Terrain._dug_before); the word that a match was decided says who won it
## (World._stay_here).
## 11 (2026-12-26): ocean and sky worlds lay fewer pages, so one seed puts other pages in a
## match's worlds than an older build would; the server's word that a stroke came to nothing also
## says which number its cast would have had (Arena.told); oil and plants say when they catch fire
## (ThingNet), and have names every machine shares for it; a wizard's drawing and its color are sent
## as `net_casting` and `net_cast_color`.
## 12 (2026-12-26): the jungle has pools again, and one seed lays pages in other places: worlds lay
## the copies that have 8 tiles of room, many of which they used to drop, and the ocean's, the
## sky's and a crowded cave world's pages lie elsewhere; the ashlands have their lava lakes in
## every world, not only the first, in other places and widths; the ground of narrow worlds has no
## cliffs where two starts meet; a person's snapshot says the heal over time on them and whether
## they sleep, and no longer the safety from each source; whoever comes in late is told what spells
## have left standing (StandingCasts, CastNode.show_to), and between friends each machine tells the
## newcomer the pits it has (Terrain._dug_before).
## 13 (2026-12-26): a latecomer is told more of what stands (#419): how far a storm, a swarm, a
## snail or a sphere has faded, how far a sphere has rolled, the page in a hound's mouth, a decoy's
## familiar, a Tide Surf still riding, where the dice of a storm, a whirlwind, spores and the like
## have got to, burning ground (StandingCasts._left_burning) and the water spells have moved
## (_poured); a --server game says nobody is at it
## (OK_UNMANNED). A narrow jungle's ground has no step beside a pool near its middle.
## The end of a Vacuum is told through ThingNet, by the machine that drives its caster: an older
## build never says it, so its bubbles would stay (#425).
## 14 (2026-12-26): a machine says whether it is coming into a scene or telling where it already is
## (Net._said_scene), which an older build does not; a wizard's marks say that a Breathe or a Mud
## Mask is on it, whose motes an older build does not show.
## 15 (2026-12-27): a world no longer tells a newcomer of pages read or books and bells laid
## (Arena._pages_gone, World._laid_before): nobody comes late to one. Godot numbers a node's
## messages by all it has (#431).
## 16 (2026-12-27): a world no longer tells every few seconds which pages still lie
## (World._pages_left): nobody comes late to one, so no machine misses a read (#432).
## 17 (2026-12-27): the beams (Eldritch Blast, Jolt) strike whoever their picture meets, and end
## there (#366). A Firewall that stands no longer tells a beat of its own (#426). The areas, columns
## and swings (and the Water Jet) touch whoever their shape meets, stone stops a fist, and a
## Stonefall's landing reaches only as far as its rock (#366). A shot leaves from the side the body
## is turned to, and streams, a scythe and a punch go that way (#429); a cast says where its stroke
## ended and which way its caster was turned. A punch, claws, a golem's fists, the Scythe (which
## is held where the cast says), a Geyser, Tide Surf and a lava ball's splash strike where they are
## drawn; water puts out a fire by the fire's shape, and the machine that decides tells the others
## that a burning plant went out; areas meet shots, rocks and snails by theirs (#366). Insect Plague
## stings only whoever an insect's picture touches, and a level adds insects instead of width
## (#410).
## 18: the dedicated server tells a person of each blow their wizard took or struck,
## for their play log (Wizard._log_blow, #446). Godot numbers a node's messages by all it has.
## 19 (2026-12-28): a page, a book and a bell hang lower and are reached by their pictures (#409),
## so the sky's pages are laid on other rows; scenery, beasts, lava and creatures' blows take hold
## where they are drawn. Net adds `_kicked` to tell a dropped player why (#460).
## 20 (2026-12-29): Phase B (#475): friend-hosting and `--server` (OK_UNMANNED) are retired; boot
## dyes validate hex colors; seat names are uniform (`Seat<k>`); Arena drops `spawn_seen`.
## 21 (2026-12-29): Phase C (#475): atomic NetSnapshot carries full Seat<k> body dicts and
## `watch_hud`; wizard MultiplayerSynchronizer removed; turret shots replicate via Mob._shot_at.
## 22 (2026-12-29): #475 review fixes: added Net._said_seat_style, Lab._ready_ack, Arena._node_gone.
## 23 (2026-12-29): Phase D (#475): added Net._set_local_pause and Net._shutdown_local.
## 24 (2026-12-29): Phase E (#475): removed Net._receive_play_log, Net._play_log_kept, and
## Wizard._log_blow; added Net._telemetry_ping, Net._report_snap, server logging, abuse hardening.
const PROTOCOL := 24
const REFUSED := "update the game"
const STARTED := "A match has already started."
const OK_SERVER := "ok, dedicated server"


## The word a server lets a joiner in with.
static func welcome() -> String:
	return OK_SERVER


## The hello a joining game sends first: its protocol number, as JSON text.
static func hello() -> PackedByteArray:
	return JSON.stringify({"protocol": PROTOCOL}).to_utf8_buffer()


## True when a connection's hello is this game's protocol. Anything else (not JSON, another shape,
## another number) is refused: a malformed hello is never let in.
static func accepts(data: PackedByteArray) -> bool:
	var json := JSON.new()
	# (parse_string would print an engine error for each bad hello)
	if json.parse(data.get_string_from_utf8()) != Error.OK:
		return false
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		return false
	var number: Variant = parsed.get("protocol")
	# (a number only: comparing text with a number is a script error, and a hello is what a
	# stranger sends)
	return (number is int or number is float) and number == PROTOCOL


## A hidden id for one connection: 128 random bits in the usual 8-4-4-4-12 layout. It comes from the
## operating system's source (Crypto), not from Dice: Dice is seeded from the world, and a seed is
## known to every machine, so an id it could make would not hide anyone.
static func new_uuid() -> String:
	var hex := Crypto.new().generate_random_bytes(16).hex_encode()
	return "%s-%s-%s-%s-%s" % [
		hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12),
	]
