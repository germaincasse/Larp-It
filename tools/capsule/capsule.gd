extends Node
## Rend la bande de personnages des capsules Steam sur fond transparent.
## Lancer : godot --path . res://tools/capsule/capsule.tscn -- <sortie.png> <largeur> <hauteur> [recul] [hauteur visee]
## Le PNG est ensuite compose avec le fond et le logo dans art/steam/capsule_main.svg.

const AVATAR := preload("res://scenes/world/avatar.tscn")
## Le larper (diable) au centre, face camera ; ses collegues le regardent de travers.
## color : index de Net.PLAYER_COLORS ; pos : (x, z) au sol ; yaw : corps ; look : tete.
const CAST: Array[Dictionary] = [
	{"color": 1, "emoji": "nerd", "hat": "headphones", "pos": Vector2(-2.25, -0.7), "yaw": 0.3, "look": 0.6},
	{"color": 3, "emoji": "starstruck", "hat": "party", "pos": Vector2(-1.15, 0.0), "yaw": 0.15, "look": 0.5},
	{"color": 0, "emoji": "smug", "hat": "tophat", "pos": Vector2(0.0, 0.9), "yaw": 0.0, "look": 0.0},
	{"color": 2, "emoji": "eyeroll", "hat": "cap", "pos": Vector2(1.15, 0.0), "yaw": -0.15, "look": -0.5},
	{"color": 7, "emoji": "zany", "hat": "propeller", "pos": Vector2(2.25, -0.7), "yaw": -0.3, "look": -0.6},
]


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var vp := SubViewport.new()
	vp.size = Vector2i(int(a[1]), int(a[2]))
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.7, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 25, 0)
	key.light_energy = 1.3
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 160, 0)
	rim.light_color = Color(1.0, 0.45, 0.8)
	rim.light_energy = 1.2
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 24
	vp.add_child(cam)
	# recul et hauteur visee (m) : cadrent la bande selon le format de la capsule
	var dist := float(a[3]) if a.size() > 3 else 7.5
	var aim := float(a[4]) if a.size() > 4 else 1.75
	cam.look_at_from_position(Vector3(0, aim, dist), Vector3(0, aim, 0))

	for c: Dictionary in CAST:
		var av: Avatar = AVATAR.instantiate()
		av.player_color = Net.PLAYER_COLORS[c.color]
		av.emoji = c.emoji
		av.display_name = ""
		vp.add_child(av)
		av.position = Vector3(c.pos.x, 0, c.pos.y)
		av.rotation.y = PI + c.yaw  # avant = -Z : on le retourne vers la camera (+Z)
		av.get_node(^"NameLabel").visible = false
		if c.hat != "":
			av.set_hat(c.hat)
		av.set_look(c.look, 0.0)

	# quelques frames pour que les poses et materiaux soient appliques
	for i in 8:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(a[0])
	get_tree().quit()
