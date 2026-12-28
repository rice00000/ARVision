extends TestCase
## The pet and a present share a local frame even on a table off to one side.

var pet: CompanionPet
var stand: Node3D
var offer := PalmOffer.new()


func _start() -> void:
	await boot()
	var mat := Node3D.new()
	app.add_child(mat)
	mat.global_position = App.head().global_position + Vector3(0.1, -0.4, -0.5)
	mat.rotation.y = -0.4
	pet = CompanionPet.make(ItemDef.find(&"pet_cat"))
	mat.add_child(pet)
	stand = Node3D.new()
	mat.add_child(stand)
	stand.position = Companion.SPOTS[2]


func test_ball_bounces_back_and_can_be_taken_away_mid_bounce() -> void:
	await _start()
	var rest := stand.position
	for interrupt in [false, true]:
		pet.use_item(&"toy_ball", stand)
		pet.live(offer, 0.8)
		expect(stand.position.y > rest.y, "the paw bounced the ball")
		expect(pet.position.distance_to(Companion.SPOTS[3]) > 0.10, "clear of the other rear stand")
		if interrupt:
			pet.cancel_use()
		else:
			pet.live(offer, 1.2)
		expect_eq(stand.position, rest, "the ball is back at its own place")
		expect_eq(pet.position, Vector3.ZERO, "the pet is home")
	stand.position = Companion.SPOTS[0]
	pet.live(offer, 0.2)
	expect_eq(stand.position, Companion.SPOTS[0], "nothing pulls the ball back")


func test_bowl_and_bed_leave_the_pet_free_to_answer_a_call_or_wish() -> void:
	await _start()
	pet.use_item(&"bowl", stand)
	pet.live(offer, 0.6)
	expect(pet.position.distance_to(stand.position) < 0.09, "close enough to drink")
	pet.attention = App.head().global_position
	pet.live(offer, 0.1)
	expect_eq(pet.position, Vector3.ZERO, "the next wish has priority")
	pet.attention = Vector3.INF
	pet.use_item(&"bed", stand)
	pet.live(offer, 0.6)
	expect_eq(pet._anim.current_animation, "sleep", "a short nap")
	var cushion := pet.position
	expect(cushion.y > 0.0 and cushion.slide(Vector3.UP) == stand.position, "on the bed")
	offer.side = &"left"
	offer.steady = true
	offer.at = App.head().global_position + Vector3(-0.1, -0.2, -0.35)
	pet.live(offer, 0.1)
	expect_eq(pet.act, CompanionPet.Act.JUMP_UP, "an open palm calls it even from the bed")
	expect(pet.position.is_equal_approx(cushion), "it jumps from the bed")
	pet.sleep(stand)
	pet.live(offer, 4.0)
	expect_eq(pet.act, CompanionPet.Act.ASLEEP, "at goodbye it stays asleep")
	expect_eq(pet.position, cushion, "all night on its bed")
	pet.settle()
	expect_eq(pet.position, Vector3.ZERO, "next time it is home")
	expect_eq(pet.body(), CompanionPet.SIZE * CompanionPet.BODY, "and full size")


func test_arranging_keeps_a_fingertip_on_a_present_from_stroking_the_pet() -> void:
	await _start()
	var strokes := record(pet.stroked)
	var reach := App.rig.pointer(&"right").tip_reach
	var finger := pet.global_position + Vector3(0.0, pet.body(), reach)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, finger))
	await frames(3)
	pet.live(offer, 0.1, false)
	expect(strokes.is_empty(), "arranging leaves the hand free")
	pet.live(offer, 0.1)
	expect_eq(strokes.size(), 1, "the fingertip can stroke again")
