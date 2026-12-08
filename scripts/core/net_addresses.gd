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
