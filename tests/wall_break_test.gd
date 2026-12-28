extends TestCase
## Through the child's eyes, a ball that has already left the hand to one side
## must finish farther out on that side, even when each hit changes sides.


func test_the_ball_dots_crack_and_pieces_follow_the_throw() -> void:
	await boot()
	var eye := App.head().global_position
	var wall := WallBreak.stand(eye, Vector3.FORWARD)
	var anchor := wall.global_transform
	var cloud: MotionCloud = preload("res://trials/motion/motion_cloud.tscn").instantiate()
	add_child(cloud)
	cloud.global_transform = App.reality.in_front(2.2)
	var material := cloud.process_material as ShaderMaterial
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.LEFT]:
		var target := wall.impact_point(way)
		var ray := target - eye
		expect(ray.dot(way) / -ray.z > ThrowBall.WALL_SPACE / ThrowBall.AHEAD, "farther to the side than the released ball")
		var flight := wall.strike(cloud, way, wall.cracks == 2, false)
		var dots := cloud.to_global(material.get_shader_parameter(&"flight_target"))
		expect(dots.is_equal_approx(target), "the ball and dots meet")
		await flight.finished
		var shards := wall.get_node(^"Shards") as MeshInstance3D
		var shader := shards.material_override as ShaderMaterial
		var impact: Vector2 = shader.get_shader_parameter(&"impact")
		expect(shards.to_global(Vector3(impact.x, impact.y, 0)).is_equal_approx(target), "the crack starts there")
		expect(shards.position.dot(way) > 0, "the opening is on the chosen side")
		expect_eq(wall.global_transform, anchor, "the wall itself never drifts")
		if wall.broken:
			var flow: Vector3 = shader.get_shader_parameter(&"flow")
			expect(flow.dot(way) > 0.95, "the pieces fly with the last throw")
			var hole := wall.get_node(^"Impact") as MeshInstance3D
			expect(hole.position.distance_to(shards.position) < 0.01, "the hole stays under the pieces")
			var layer := hole.material_override.render_priority
			expect(layer > SimReality.FILTER.render_priority and shader.render_priority > layer,
				"the room's transparent filter cannot paint over the opening or shards")
	expect(wall.broken, "three hits still break the wall")


func test_slanted_wall_follows_the_childs_right_and_keeps_depth_throws_centred() -> void:
	await boot()
	App.reality.take_seat()
	var facing := Basis(Vector3.UP, 1.9)
	var wall := WallBreak.stand(App.head().global_position, -facing.z)
	wall.rotate_y(0.42)
	var way := (facing.x + Vector3.UP * 0.3 - facing.z * 0.5).normalized()
	var offset := wall.impact_point(way) - wall.global_position
	expect(offset.dot(facing.x) > 0.5 and offset.y > 0.0, "right and up from the seat")
	expect(absf(offset.dot(wall.global_basis.z)) < 0.001, "the strike stays on the wall")
	for depth: Vector3 in [facing.z, -facing.z]:
		expect(wall.impact_point(depth).is_equal_approx(wall.global_position), "depth has no sideways bias")


func test_fixed_seating_keeps_the_default_wall_in_view() -> void:
	await boot()
	var eye := App.head().global_position
	var measured := WallBreak.aim(eye, Vector3.FORWARD)
	App.reality.take_seat()
	var seated := WallBreak.aim(eye, Vector3.FORWARD)
	expect(measured.found and not seated.found, "the fixed seat has no wall measurements")
	expect(seated.distance < measured.distance, "the room cannot hide the virtual wall")
	expect(is_equal_approx(seated.hole.x / seated.distance, measured.hole.x / measured.distance), "same apparent width")
