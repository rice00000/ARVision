extends TestCase


func test_the_reveal_wave_fades_before_it_traces_the_work_plane() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(200, 200)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera := Camera3D.new()
	camera.set_orthogonal(1.0, 0.05, 2.0)   # overhead, 5 mm per pixel
	camera.position = Vector3.UP
	camera.rotation.x = -PI * 0.5
	viewport.add_child(camera)
	var fx := RevealFx.new()
	viewport.add_child(fx)
	var table := Surface.new(&"table", Transform3D.IDENTITY, Vector2(0.8, 0.5))
	var wave := fx._plane(table, &"table", null)

	# Two points on the same wavefront, one in open space and one just inside the near edge.
	wave.set_shader_parameter(&"radius", 0.25)
	await frames(3)
	var image := viewport.get_texture().get_image()
	expect(image.get_pixel(149, 100).a > 0.08, "the warm band is visible inside the table")
	expect(image.get_pixel(100, 149).a < 0.02, "the near edge stays clear")

	wave.set_shader_parameter(&"radius", 0.43)
	await frames(3)
	image = viewport.get_texture().get_image()
	expect(image.get_pixel(179, 100).a < 0.02, "no bright side edge")
	expect(image.get_pixel(174, 144).a < 0.02, "no light filling the corner")
	viewport.free()
