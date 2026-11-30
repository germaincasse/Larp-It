extends Node
## Rend la scene des capsules Steam sur fond transparent : un expose qui tourne mal.
## Lancer : godot --path . res://tools/capsule/capsule.tscn -- <sortie.png> <largeur> <hauteur> [recul] [hauteur visee]
## Ecrit aussi <sortie>.txt : une ligne "x y role" par personnage (dessus de la tete a
## l'ecran, en pixels), pour que compose.sh pose les bulles "?" et "!" au bon endroit.
## Le PNG est ensuite compose avec le fond et le logo dans art/steam/capsule_*.svg.

const AVATAR := preload("res://scenes/world/avatar.tscn")
## L'orateur (le larpeur qui transpire, micro en main) au centre ; deux collegues le
## montrent du doigt, un lui lance une tomate, une fan saute de joie.
## color : index de Net.PLAYER_COLORS ; pos : pieds (x, hauteur, z) ; yaw : corps (0 = face
## camera, + = tourne vers la droite de l'image) ; look : tete ; anim, t : clip de la
## Universal Animation Library fige a l'instant t (s) ; role : bulle de compose.sh.
const CAST: Array[Dictionary] = [
	{"color": 1, "emoji": "nerd", "hat": "headphones", "pos": Vector3(-1.2, 0.0, 0.0), "yaw": 0.9, "look": 0.0,
		"anim": &"Pistol_Aim_Neutral", "t": 0.3, "role": "suspect"},
	{"color": 3, "emoji": "starstruck", "hat": "party", "pos": Vector3(-2.3, 0.3, -0.6), "yaw": 0.35, "look": 0.4,
		"anim": &"Jump", "t": 0.35, "role": "fan"},
	{"color": 0, "emoji": "hot", "hat": "tophat", "pos": Vector3(0.0, 0.0, 0.9), "yaw": 0.0, "look": 0.0,
		"mic": true, "role": "speaker"},
	{"color": 2, "emoji": "smug", "hat": "cowboy", "pos": Vector3(1.2, 0.0, 0.0), "yaw": -0.8, "look": -0.2,
		"anim": &"Spell_Simple_Shoot", "t": 0.35, "role": "thrower"},
	{"color": 7, "emoji": "zany", "hat": "wizard", "pos": Vector3(2.3, 0.0, -0.6), "yaw": -1.0, "look": 0.0,
		"anim": &"Pistol_Aim_Neutral", "t": 0.3, "role": "suspect"},
]
## Objets en vol (et la tomate deja ecrasee sur l'orateur) : modele, position, rotation (deg), echelle.
const PROPS: Array[Dictionary] = [
	{"model": "res://assets/models/tomato.glb", "pos": Vector3(0.6, 1.72, 0.55), "rot": Vector3(20, 40, 10), "scale": 1.5},
	{"model": "res://assets/models/tomato.glb", "pos": Vector3(0.36, 2.15, 0.75), "rot": Vector3(-30, 10, 35), "scale": 1.25},
	{"model": "res://assets/models/rose.glb", "pos": Vector3(-0.72, 1.95, 0.6), "rot": Vector3(0, 30, 65), "scale": 1.5},
	{"model": "res://assets/models/paper_ball.glb", "pos": Vector3(1.75, 2.45, -0.3), "rot": Vector3(10, 20, 0), "scale": 1.4},
	{"model": "res://assets/models/tomato_splat.glb", "pos": Vector3(0.12, 0.95, 1.14), "rot": Vector3(90, 0, 0), "scale": 0.5},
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
	# recul et hauteur visee (m) : cadrent la scene selon le format de la capsule
	var dist := float(a[3]) if a.size() > 3 else 7.5
	var aim := float(a[4]) if a.size() > 4 else 1.75
	cam.look_at_from_position(Vector3(0, aim, dist), Vector3(0, aim, 0))

	var avatars: Array[Avatar] = []
	for c: Dictionary in CAST:
		var av: Avatar = AVATAR.instantiate()
		av.player_color = Net.PLAYER_COLORS[c.color]
		av.emoji = c.emoji
		av.display_name = ""
		av.mic_shown = c.get("mic", false)
		vp.add_child(av)
		av.position = c.pos
		av.rotation.y = PI + c.yaw  # avant = -Z : on le retourne vers la camera (+Z)
		av.name_shown = false
		if c.hat != "":
			av.set_hat(c.hat)
		av.set_look(c.look, 0.0)
		avatars.append(av)
	for p: Dictionary in PROPS:
		var prop: Node3D = (load(p.model) as PackedScene).instantiate()
		vp.add_child(prop)
		prop.position = p.pos
		prop.rotation_degrees = p.rot
		prop.scale = Vector3.ONE * float(p.scale)

	# quelques frames pour que materiaux et clips soient en place, puis les poses figees
	for i in 4:
		await get_tree().process_frame
	for i in CAST.size():
		if CAST[i].has("anim"):
			var player: AnimationPlayer = avatars[i].get(&"_anim")
			player.play(CAST[i].anim, 0.0)
			player.seek(float(CAST[i].t), true)
			player.pause()
	for i in 4:
		await get_tree().process_frame

	var heads := PackedStringArray()
	for i in CAST.size():
		var top := avatars[i].get_eye_position() + Vector3(0, 0.75, 0)
		var s := cam.unproject_position(top)
		# echelle des bulles : pixels par metre a cette profondeur, rapportes a la capsule principale
		var k := (cam.unproject_position(top + Vector3(1, 0, 0)).x - s.x) / 221.0
		heads.append("%d %d %s %.3f" % [roundi(s.x), roundi(s.y), CAST[i].role, k])
	for p: Dictionary in PROPS:
		if str(p.model).ends_with("/tomato.glb"):
			var s := cam.unproject_position(p.pos)
			var kt := (cam.unproject_position(p.pos + Vector3(1, 0, 0)).x - s.x) / 221.0
			heads.append("%d %d tomato %.3f" % [roundi(s.x), roundi(s.y), kt])
	FileAccess.open(a[0].get_basename() + ".txt", FileAccess.WRITE).store_string("\n".join(heads) + "\n")
	vp.get_texture().get_image().save_png(a[0])
	get_tree().quit()
