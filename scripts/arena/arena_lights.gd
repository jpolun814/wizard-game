class_name ArenaLights
extends RefCounted

## Caches every PointLight2D in an Arena, refreshed at most once every `every` physics frames.
## (The tree walk is shared by every wizard's eyes instead of repeated per wizard.)


static func in_scene(arena: Arena, every: int) -> Array:
	var frame := Engine.get_physics_frames()
	var cache: Dictionary = arena.get_meta(&"lights_cache", {})
	var last := int(cache.get("frame", -1))
	if cache.is_empty() or frame - last >= every or frame < last:
		cache = {"frame": frame, "lights": arena.find_children("*", "PointLight2D", true, false)}
		arena.set_meta(&"lights_cache", cache)
	return cache["lights"]


static func clear(arena: Arena) -> void:
	arena.remove_meta(&"lights_cache")
