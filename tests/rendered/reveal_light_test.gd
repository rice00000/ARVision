extends TestCase


func _transparent_view(size: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(size, size)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	return viewport


func test_the_reveal_wave_fades_before_it_traces_the_work_plane() -> void:
	var viewport := _transparent_view(200)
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


func test_both_lantern_halos_leave_the_corners_clear_in_passthrough() -> void:
	var viewport := _transparent_view(160)
	var camera := Camera3D.new()
	camera.set_orthogonal(0.56, 0.05, 2.0)
	viewport.add_child(camera)
	var previous := Lantern.ring
	for style: StringName in [&"solid", &"soft"]:
		Lantern.ring = style
		var lamp := Lantern.make(viewport, Vector3.FORWARD - Lantern.GLASS, false)
		lamp.get_child(0).hide()   # isolate the halo from the opaque model
		await frames(3)
		var image := viewport.get_texture().get_image()
		var centre := image.get_pixel(80, 80)
		var shoulder := image.get_pixel(110, 80)
		var corner := image.get_pixel(130, 130)   # inside both quads, beyond visible glow
		expect(centre.r > shoulder.r and shoulder.r > 0.02, "%s: a warm centre with a soft falloff" % style)
		expect(corner.a < 0.01 and corner.r < 0.01, "%s: no rectangular colour or alpha" % style)
		lamp.free()
	Lantern.ring = previous
	viewport.free()
