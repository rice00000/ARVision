extends TestCase
## Turn to fit, CV part (modules/cv/shape_cv.gd), on the drawn outline of a "cup" seen from three sides.
## Photographs: tests/turn_to_fit_test.gd.
##   godot --headless --xr-mode off --fixed-fps 60 --path . res://tests/run.tscn -- --profile=test --only=shape_cv

const MAT := Color.BLACK
const CUP := Color.WHITE


## A 160 × 120 outline picture: a mug drawn with rectangles on the mat.
## [param handle]: "left", "right" or "toward" (handle pointing at you: it hides
## behind the body, so the outline is a plain, slightly wider body).
func _cup_picture(handle: String, at := Vector2i(60, 30), scale := 1.0) -> Image:
	var image := Image.create(160, 120, false, Image.FORMAT_RGBA8)
	image.fill(MAT)
	var s := func(v: int) -> int: return roundi(v * scale)
	var body := Rect2i(at, Vector2i(s.call(36), s.call(46)))
	if handle == "toward":
		body = Rect2i(at - Vector2i(s.call(3), 0), Vector2i(s.call(42), s.call(46)))
	image.fill_rect(body, CUP)
	if handle != "toward":
		# a ring: outer square in cup colour, inner square back to mat = the opening
		var outer := Rect2i(Vector2i(body.end.x - s.call(2), at.y + s.call(10)), Vector2i(s.call(16), s.call(22)))
		if handle == "left":
			outer.position.x = body.position.x - s.call(14)
		image.fill_rect(outer, CUP)
		image.fill_rect(outer.grow(-s.call(5)), MAT)
		image.fill_rect(body, CUP) # body drawn over the ring's inner edge
	return image


func _look(image: Image) -> Dictionary:
	return ShapeCV.target_from_mask(image, Rect2i(0, 0, 160, 120))


func test_biggest_blob_drops_specks_and_keeps_the_handle_hole() -> void:
	var image := _cup_picture("right")
	image.fill_rect(Rect2i(10, 100, 3, 3), CUP) # a speck of lint
	image.convert(Image.FORMAT_L8)
	var m := PackedByteArray()
	for value in image.get_data():
		m.append(int(value > 127))
	expect_eq(m[101 * 160 + 11], 1, "the speck is in the raw mask")
	var blob := ShapeCV.largest_blob(m, 160, 120)
	expect_eq(blob.mask[101 * 160 + 11], 0, "the speck is gone")
	expect_eq(blob.mask[50 * 160 + 80], 1, "the body stays")
	# the handle's opening: inside the ring on the right (ring x 94..110, y 40..62)
	expect_eq(blob.mask[51 * 160 + 102], 0, "the handle opening stays open")
	expect_eq(blob.mask[51 * 160 + 96], 1, "the handle itself is part of the cup")


func test_empty_mat_finds_nothing() -> void:
	var image := Image.create(160, 120, false, Image.FORMAT_RGBA8)
	image.fill(MAT)
	var result := _look(image)
	expect(not result.ok, "nothing on the mat")
	expect_eq(result.why, "nothing", "reason: nothing")


func test_distance_and_position_dont_change_the_shape() -> void:
	var near := _look(_cup_picture("right", Vector2i(50, 20), 1.3))
	var far := _look(_cup_picture("right", Vector2i(70, 40), 0.8))
	var score := ShapeCV.iou(near.shape, far.shape)
	expect(score > 0.85, "same view, different size and place: IoU %.2f" % score)


func test_a_shape_matches_itself_better_than_its_mirror_image() -> void:
	var right: PackedByteArray = _look(_cup_picture("right")).shape
	expect_eq(ShapeCV.iou(right, right), 1.0, "a shape matches itself")
	var mirror: PackedByteArray = _look(_cup_picture("left")).shape
	expect(ShapeCV.iou(right, mirror) < 0.8, "its mirror image doesn't: %.2f" % ShapeCV.iou(right, mirror))


func test_three_views_are_told_apart() -> void:
	var views := ["left", "right", "toward"]
	var targets: Array[PackedByteArray] = []
	for view: String in views:
		targets.append(_look(_cup_picture(view)).shape)
	# a fresh look at each view, a bit bigger and elsewhere in the picture
	for i in views.size():
		var live: PackedByteArray = _look(_cup_picture(views[i], Vector2i(55, 25), 1.15)).shape
		var scores := targets.map(func(target: PackedByteArray) -> float: return ShapeCV.iou(live, target))
		var best := scores.find(scores.max())
		var sorted := scores.duplicate()
		sorted.sort()
		var margin: float = sorted[2] - sorted[1]
		expect_eq(views[best], views[i], "%s is recognised (scores %s)" % [views[i], str(scores)])
		expect(margin >= 0.08, "%s wins clearly: margin %.2f" % [views[i], margin])


func test_outline_is_the_border_of_the_shape() -> void:
	var m := PackedByteArray()
	m.resize(10 * 10)
	for y in range(2, 8):
		for x in range(2, 8):
			m[y * 10 + x] = 1 # a 6 × 6 square
	var line := ShapeCV.outline(m, 10, 10)
	var count := 0
	for v in line:
		count += v
	expect_eq(count, 20, "a 6 × 6 square has 20 border pixels")
	expect_eq(line[5 * 10 + 5], 0, "the inside is not outline")
	expect_eq(line[2 * 10 + 2], 1, "a corner is outline")
	var thick := ShapeCV.outline(m, 10, 10, 2)
	expect_eq(thick[3 * 10 + 3], 1, "thickness 2 reaches one pixel further in")
