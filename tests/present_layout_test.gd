extends TestCase

const Layout := preload("res://modules/companion/present_layout.gd")


func test_older_visits_keep_the_same_places_and_can_retrieve_the_rest() -> void:
	var layout := Layout.new()
	var earned: Array[StringName] = [&"toy_ball", &"bowl", &"bed", &"lamp", &"plant", &"toy_ring"]
	layout.restore(earned, null)
	expect_eq(layout.slots, [&"plant", &"toy_ring", &"bed", &"lamp"], "original rotation")
	expect_eq(layout.stored(earned), [&"bowl", &"toy_ball"], "earlier presents, newest first")
	earned.append(&"toy_drum")
	expect_eq(layout.receive(&"toy_drum"), -1, "no space left")
	expect_eq(layout.stored(earned), [&"toy_drum", &"bowl", &"toy_ball"], "the new present is in front")
	expect(layout.place(earned, &"bowl", 2), "replace the bed")
	expect_eq(layout.stored(earned), [&"toy_drum", &"bed", &"toy_ball"], "the bed is available again")


func test_move_store_and_restore_empty_places() -> void:
	var layout := Layout.new()
	var earned: Array[StringName] = [&"bowl", &"bed"]
	layout.restore(earned, null)
	expect(layout.move(0, 1), "swap")
	expect(layout.move(1, 3), "move to an empty place")
	expect(layout.move(0, -1), "store")
	layout.restore(earned, JSON.parse_string(JSON.stringify(layout.slots)))
	expect_eq(layout.slots, [&"", &"", &"", &"bowl"], "the other places stay empty")
	expect_eq(layout.stored(earned), [&"bed"], "the bed stays put away")
	earned.append(&"lamp")
	expect_eq(layout.receive(&"lamp"), 0, "first empty place")
	expect_eq(layout.slots, [&"lamp", &"", &"", &"bowl"], "kept the bowl in place")


func test_no_extra_copies_even_with_bad_save_data() -> void:
	var layout := Layout.new()
	var earned: Array[StringName] = [&"bed", &"bed", &"lamp"]
	layout.restore(earned, ["bed", &"bed", "bed", "bowl", "lamp"])
	expect_eq(layout.slots, [&"bed", &"bed", &"", &""], "only earned copies in valid places")
	expect(not layout.place(earned, &"bed", 2), "no spare bed")
	expect(not layout.move(2, 0) and not layout.move(1, 4) and not layout.place(earned, &"lamp", -1), "bad moves")
	expect(layout.move(0, -1) and layout.move(1, -1), "store both beds")
	expect_eq(layout.stored(earned), [&"lamp", &"bed"], "one bubble per kind")
	expect_eq(earned, [&"bed", &"bed", &"lamp"], "the collection is unchanged")
