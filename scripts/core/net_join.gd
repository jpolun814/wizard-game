class_name NetJoin
extends RefCounted

## The rules a connection meets before the server lets it in: the protocol number both sides must
## share, and the hidden id the server gives each connection. Kept apart from Net so the rules can
## be read and checked on their own (#475).

## Bump when a wire message, RPC signature/order, or world-gen seed layout changes. A game with
## another number is refused at the door with "update the game" instead of desyncing mid-match.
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
