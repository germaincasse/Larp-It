extends "res://tests/test_case.gd"
## autoloads/graphics.gd : chaque niveau coupe ses effets, et High rend les reglages de la scene.

const GraphicsScript := preload("res://autoloads/graphics.gd")
const ProfileScript := preload("res://autoloads/profile.gd")


func test_levels_cut_effects_and_high_restores_them() -> void:
	var graphics: Node = GraphicsScript.new()
	var neon := OmniLight3D.new()
	var spot := SpotLight3D.new()
	var plain := SpotLight3D.new()  # sans ombre dans sa scene : n'en gagne jamais
	neon.shadow_enabled = true
	spot.shadow_enabled = true
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ssao_enabled = true
	world.environment.volumetric_fog_enabled = true
	var view := SubViewport.new()
	view.size = Vector2i(2560, 1440)
	view.msaa_3d = Viewport.MSAA_4X
	var flat := SubViewport.new()  # vue 2D : on n'y touche pas
	# niveau : ombre neon, ombre spot, ssao, brouillard, msaa, echelle 3D
	for row: Array in [[2, true, true, true, true, 2, 1.0], [0, false, false, false, false, 0, 0.5],
			[1, false, true, false, true, 1, 0.75], [2, true, true, true, true, 2, 1.0]]:
		graphics._level = row[0]
		for node: Node in [neon, spot, plain, world, view, flat]:
			graphics._apply(node)
		var label := "niveau %d : " % row[0]
		eq(neon.shadow_enabled, row[1], label + "ombre des neons")
		eq(spot.shadow_enabled, row[2], label + "ombre des projecteurs")
		eq(plain.shadow_enabled, false, label + "lumiere sans ombre")
		eq(world.environment.ssao_enabled, row[3], label + "ssao")
		eq(world.environment.volumetric_fog_enabled, row[4], label + "brouillard")
		eq(view.msaa_3d, row[5], label + "msaa")
		near(view.scaling_3d_scale, row[6], 0.001, label + "echelle")
		eq(flat.scaling_3d_scale, 1.0, label + "vue 2D")
	for node: Node in [neon, spot, plain, world, view, flat, graphics]:
		node.free()


func test_auto_steps_down_and_choice_wins() -> void:
	var p: Node = ProfileScript.new()
	p._read_only = true
	eq(p.graphics_level(), 2, "Auto part de High")
	for expected in [1, 0, 0]:
		p.lower_auto_graphics()
		eq(p.graphics_level(), expected, "Auto descend d'un cran, jamais sous Low")
	p.set_graphics(1)
	eq(p.graphics_level(), 1, "le choix du joueur passe avant Auto")
	p.set_graphics(p.GRAPHICS_AUTO)
	eq(p.graphics_level(), 2, "rechoisir Auto refait la mesure")
	p.free()
