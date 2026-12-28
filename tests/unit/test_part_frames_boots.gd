extends GutTest

## Boot dye paths: every boot color (named or custom hex dye) must resolve to the recolorable
## "boot" sprite and produce a 4-color palette ramp; "bare" must resolve to "bare".


func _slot(name: String) -> Dictionary:
	for slot: Dictionary in PartFrames.manifest()["slots"]:
		if slot["name"] == name:
			return slot
	return {}


func test_hex_dye_boots_resolve_to_boot_sprite() -> void:
	var far_slot := _slot("far_boot")
	var near_slot := _slot("near_boot")
	assert_false(far_slot.is_empty(), "far_boot slot missing from manifest")
	assert_false(near_slot.is_empty(), "near_boot slot missing from manifest")

	for hex: String in LikenessPanel.DYE_STRIP:
		var look := PartsLook.with_option(PartsLook.default_look(), "boots", hex)
		assert_true(PartsLook.is_valid(look), "look with boot hex %s should be valid" % hex)
		var cfg := PartsLook.decode(look)
		assert_eq(PartFrames.layer_path(far_slot, cfg), PartFrames.DIR + "far_boot/boot.res")
		assert_eq(PartFrames.layer_path(near_slot, cfg), PartFrames.DIR + "near_boot/boot.res")
		assert_eq(PartFrames.slot_palette("far_boot", cfg).size(), 4)
		assert_eq(PartFrames.slot_palette("near_boot", cfg).size(), 4)


func test_named_and_bare_boots_resolve() -> void:
	var far_slot := _slot("far_boot")
	var near_slot := _slot("near_boot")

	var brown := PartsLook.decode(PartsLook.with_option(PartsLook.default_look(), "boots", "brown"))
	assert_eq(PartFrames.layer_path(far_slot, brown), PartFrames.DIR + "far_boot/boot.res")
	assert_eq(PartFrames.layer_path(near_slot, brown), PartFrames.DIR + "near_boot/boot.res")

	var bare := PartsLook.decode(PartsLook.with_option(PartsLook.default_look(), "boots", "bare"))
	assert_eq(PartFrames.layer_path(far_slot, bare), PartFrames.DIR + "far_boot/bare.res")
	assert_eq(PartFrames.layer_path(near_slot, bare), PartFrames.DIR + "near_boot/bare.res")
