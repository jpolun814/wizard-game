class_name NetAddresses
extends RefCounted

## The addresses this machine can be reached at on the home network: the ones a friend
## types to join.
## Virtual adapters (VPNs, Docker, WSL, Hyper-V) are left out: nobody can reach a game through them.
const VIRTUAL_CARDS := ["vethernet", "virtual", "vmware", "vbox", "hyper-v", "wsl", "loopback",
	"docker", "tailscale", "zerotier"]


static func local() -> Array[String]:
	var found: Array[String] = []
	for card: Dictionary in IP.get_local_interfaces():
		var card_name: String = (card["friendly"] + " " + card["name"]).to_lower()
		if VIRTUAL_CARDS.any(func(word: String) -> bool: return card_name.contains(word)):
			continue
		for address: String in card["addresses"]:
			if (address.count(".") == 3 and not address.begins_with("127.")
					and not address.begins_with("169.254.")):
				found.append(address)
	return found


## Asks the home router to forward `port` (UDP) via UPnP and returns the configured UPNP object
## (or null if discovery/mapping failed). Runs on a worker thread since discovery takes seconds.
static func open_upnp(port: int) -> UPNP:
	var upnp := UPNP.new()
	var found := upnp.discover()
	if (found != UPNP.UPNP_RESULT_SUCCESS or upnp.get_gateway() == null
			or not upnp.get_gateway().is_valid_gateway()):
		print(
			("server: no router answered the UPnP call (error %d): "
			+ "the router may have it switched off") % found
		)
		return null
	var mapped := upnp.add_port_mapping(port, port, "Wizard game", "UDP")
	if mapped != UPNP.UPNP_RESULT_SUCCESS:
		print("server: the router refused to open port %d (error %d)" % [port, mapped])
		return null
	var address := upnp.query_external_address()
	print("server: port %d is open on the router. Join at %s:%d" % [port, address, port])
	print(
		"server: (if that address starts with 10., 100.64 to 100.127, 172.16 to 172.31 or 192.168., "
		+ "the line is shared and it will not work from outside)"
	)
	return upnp
