class_name SpeakerDeath
extends Node3D
## Mort de dessin anime de l'orateur quand tout le public a buzze (Game.is_buzzed_out), pendant
## les rules.buzz_out_delay secondes avant l'expose suivant. Chaque machine la joue chez elle et tire
## la meme (pick). La salle (stage_phase) la pose, lui confie l'orateur et la libere a la phase
## suivante, ou elle remet l'avatar a sa place.
##
## Ajouter une mort : une ligne dans DEFS, et une methode du nom de son id precede de "_".

## Le moment fort : la salle tremble, le public saute.
signal impact

## voice : hauteur ou glisse la voix de l'orateur (1 : normale).
const DEFS: Array[Dictionary] = [
	{"id": &"trapdoor", "voice": 0.5},
	{"id": &"giant_buzzer", "voice": 0.6},
	{"id": &"rocket", "voice": 1.7},
	{"id": &"hook", "voice": 1.0},
	{"id": &"bowling", "voice": 1.0},
	{"id": &"balloon", "voice": 1.9},
	{"id": &"ufo", "voice": 1.5},
	{"id": &"recycle_bin", "voice": 1.0},
	{"id": &"printer", "voice": 1.6},
	{"id": &"stapler", "voice": 1.3},
	{"id": &"water_cooler", "voice": 0.6},
	{"id": &"crumple", "voice": 1.5},
	{"id": &"cubicle", "voice": 0.8},
	{"id": &"blue_screen", "voice": 0.5},
	{"id": &"backspace", "voice": 1.0},
	{"id": &"curtain", "voice": 1.2},
	{"id": &"magnifier", "voice": 1.4},
	{"id": &"doodle", "voice": 1.7},
	{"id": &"banana", "voice": 1.5},
	{"id": &"giant_tomato", "voice": 0.6},
	{"id": &"cannon", "voice": 1.6},
	{"id": &"pigeon", "voice": 1.4},
]

const RED_TIME := 0.7  ## secondes de lumieres rouges au debut : ensuite on voit les couleurs
const NECK := 1.4  ## hauteur du cou au-dessus des pieds, en metres
const WING := 14.0  ## distance des coulisses, de chaque cote, en metres

## (dev, death_show) index dans DEFS joue a chaque fois, -1 : tirage normal.
static var forced := -1

var _avatar: Avatar
## Objets accroches a l'avatar, a liberer avec la mort.
var _worn: Array[Node] = []


## Mort de cet expose, la meme chez tous : ordre melange par la roue de la manche, que l'hote a
## envoyee a tous. Aucune ne revient dans une manche tant qu'il y en a autant que d'exposes.
static func pick(wheel: Array[int], round_index: int, talk_index: int) -> int:
	if forced >= 0:
		return forced
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([str(wheel), round_index])
	var order := range(DEFS.size())
	for i in range(order.size() - 1, 0, -1):  # Array.shuffle ne prend pas de graine
		var j := rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	return order[talk_index % order.size()]


## A appeler une fois dans l'arbre.
func play(avatar: Avatar, index: int) -> void:
	_avatar = avatar
	avatar.drop_ragdoll()
	# Pieds au sol : il a pu se faire buzzer en plein saut.
	var feet := avatar.global_position
	var down := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.5, feet + Vector3.DOWN * 4.0, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	if not ground.is_empty():
		avatar.global_position.y = (ground["position"] as Vector3).y
	global_position = avatar.global_position
	avatar.set_walking(0.0)
	call("_" + String(DEFS[index]["id"]))


func _exit_tree() -> void:
	for node in _worn:
		if is_instance_valid(node):
			node.queue_free()


# --- Outils ------------------------------------------------------------------------

func _solid(mesh: Mesh, color: Color, at: Vector3 = Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	parent.add_child(part)
	return part


## Sans ombrage : lueur, trou noir, faisceau. Transparent si la couleur l'est.
func _glow(mesh: Mesh, color: Color, at: Vector3 = Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var part := _solid(mesh, color, at, parent)
	var material := part.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


static func _cylinder(bottom: float, top: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _ball(radius: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	return mesh


## Modele agrandi a `height` metres de haut, pose sur le sol (ou centre sur l'origine), dans un noeud a lui.
func _prop(model: Node3D, height: float, centered: bool = false) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.add_child(model)
	var bounds := AABB()
	for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var box := holder.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	var grow := height / maxf(bounds.size.y, 0.001)
	var origin := bounds.get_center()
	if not centered:
		origin.y = bounds.position.y
	model.scale *= grow
	model.position = (model.position - origin) * grow
	return holder


## Ce qui reste de lui : son chapeau, ou son micro s'il n'en a pas.
func _left_behind() -> Node3D:
	for hat: Node3D in _avatar.get_node(^"Model/Avatar/Body/Head/Hats").get_children():
		if hat.visible:
			return _prop(hat.duplicate(), 0.4)
	return _prop(preload("res://assets/models/microphone.glb").instantiate(), 0.4)


## Etape de `tween` : `node` tombe du plafond sur `rest`, dans un nuage de poussiere.
func _slam(tween: Tween, node: Node3D, rest: Vector3) -> void:
	node.position = rest + Vector3.UP * 9.0
	tween.tween_property(node, "position", rest, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		Sfx.play("death_slam", 0.0)
		Burst.spawn(self, _at(rest + Vector3.UP * 0.1), Burst.SMOKE, 40, 4.5, -2.0, 0.18, 0.8))


## Etape de `tween` : `node` va de `from` a `to` en cloche, `height` metres au-dessus de la ligne droite.
static func _arc(tween: Tween, node: Node3D, from: Vector3, to: Vector3, height: float, time: float) -> void:
	tween.tween_method(func(t: float) -> void:
		node.position = from.lerp(to, t) + Vector3.UP * 4.0 * height * t * (1.0 - t), 0.0, 1.0, time)


## Transforme une gerbe en jet continu.
static func _stream(burst: CPUParticles3D, spread: float) -> CPUParticles3D:
	burst.one_shot = false
	burst.explosiveness = 0.0
	burst.spread = spread
	return burst


func _screen_center() -> Vector3:
	return (get_parent().get_node(^"BigScreen") as Node3D).global_position


func _at(offset: Vector3) -> Vector3:
	return global_position + offset


func _vanish() -> void:
	_avatar.visible = false


# --- Les morts ---------------------------------------------------------------------

## Une trappe s'ouvre, il court dans le vide un instant, puis tombe. La trappe se referme.
func _trapdoor() -> void:
	var hole := PlaneMesh.new()
	hole.size = Vector2(1.6, 1.6)
	_glow(hole, Color.BLACK, Vector3.UP * 0.02)  # le rond rouge du sol monte a 0.01
	var hinges: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side * 0.8, 0.02, 0.0)
		add_child(hinge)
		_solid(_box(Vector3(0.8, 0.05, 1.6)), Color("#6b3f22"), Vector3(-side * 0.4, 0.0, 0.0), hinge)
		hinges.append(hinge)
	# Les battants tombent dans le trou, qui n'est qu'un carre noir : vus d'en haut, ils raccourcissent.
	var swing := func(angle: float) -> void:
		for hinge in hinges:
			hinge.scale.x = maxf(cos(angle), 0.02)
	_avatar.global_position.y += 0.045  # debout sur les battants
	Sfx.play("death_trapdoor", 0.0)
	_avatar.set_walking(1.0)
	_avatar.set_look(0.0, -0.9)
	var tween := create_tween()
	tween.tween_method(swing, 0.0, PI / 2.0, 0.18).set_ease(Tween.EASE_IN)
	tween.tween_interval(1.0)
	tween.tween_callback(Sfx.play.bind("death_fall", -4.0, 1.3))
	tween.tween_property(_avatar, "global_position:y", global_position.y - 3.0, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_vanish)
	tween.tween_interval(0.35)
	tween.tween_method(swing, PI / 2.0, 0.0, 0.13).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		Sfx.play("death_trapdoor", 0.0, 0.7)
		Burst.spawn(self, _at(Vector3.UP * 0.1), Burst.SMOKE, 40, 3.0, -2.0, 0.16, 0.9)
		impact.emit())


## Un buzzer geant lui tombe dessus, puis remonte : il reste une crepe.
func _giant_buzzer() -> void:
	var buzzer := Node3D.new()
	buzzer.position.y = 10.0
	add_child(buzzer)
	_solid(_cylinder(1.15, 1.05, 0.4), Color("#2d2f36"), Vector3.UP * 0.2, buzzer)
	_glow(_cylinder(0.9, 0.78, 0.45), Color("#ff3b30"), Vector3.UP * 0.6, buzzer)
	var shade := _glow(_cylinder(1.1, 1.1, 0.01), Color(0.0, 0.0, 0.0, 0.55), Vector3.UP * 0.02)
	shade.scale = Vector3(0.15, 1.0, 0.15)
	_avatar.set_look(0.0, 1.0)
	var tween := create_tween()
	tween.tween_property(shade, "scale", Vector3.ONE, 0.9)
	tween.parallel().tween_callback(Sfx.play.bind("throw_whoosh", 2.0, 0.5)).set_delay(0.6)
	tween.parallel().tween_property(buzzer, "position:y", 0.0, 0.35).set_delay(0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		shade.queue_free()
		_avatar.scale = Vector3(1.7, 0.06, 1.7)
		Sfx.play("death_clang", 0.0, 0.8)
		Sfx.play("buzzer", 0.0, 0.7)
		Burst.spawn(self, _at(Vector3.UP * 0.1), Burst.SMOKE, 60, 5.0, -2.0, 0.2, 0.9)
		impact.emit())
	tween.tween_interval(0.8)
	tween.tween_property(buzzer, "position:y", 10.0, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	# La crepe fremit quand on la decolle.
	tween.parallel().tween_property(_avatar, "scale:y", 0.06, 1.0).from(0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


## Une fusee dans le dos, mise a feu, decollage, feu d'artifice.
func _rocket() -> void:
	var rocket := Node3D.new()
	rocket.position = Vector3(0.0, 1.0, 0.3)
	_avatar.add_child(rocket)
	_worn.append(rocket)
	_solid(_cylinder(0.16, 0.16, 0.8), Color("#f1f1f4"), Vector3.ZERO, rocket)
	_solid(_cylinder(0.16, 0.0, 0.32), Color("#ff3b30"), Vector3.UP * 0.56, rocket)
	for i in 3:
		var fin := _solid(_box(Vector3(0.04, 0.3, 0.2)), Color("#ff3b30"), Vector3.ZERO, rocket)
		fin.basis = Basis(Vector3.UP, TAU * i / 3.0)
		fin.position = fin.basis * Vector3(0.0, -0.35, 0.22)
	rocket.scale = Vector3.ONE * 0.01
	var foot := _avatar.global_position
	var shiver := func(amount: float) -> void:
		_avatar.global_position = foot + Vector3(randf_range(-amount, amount), 0.0, randf_range(-amount, amount))
	_avatar.set_look(0.9, 0.0)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("popup"))
	tween.tween_property(rocket, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_interval(0.25)
	tween.tween_callback(func() -> void:
		_avatar.set_look(0.0, 0.6)
		Sfx.play("death_launch", 0.0)
		_stream(Burst.spawn(rocket, rocket.to_global(Vector3.DOWN * 0.45), Burst.FIRE, 60, 5.0, 0.0, 0.16, 0.45), 14.0).direction = Vector3.DOWN
		Burst.spawn(self, _at(Vector3.UP * 0.1), Burst.SMOKE, 70, 4.0, 0.5, 0.26, 1.6))
	tween.tween_method(shiver, 0.01, 0.07, 0.6)
	tween.tween_property(_avatar, "global_position:y", foot.y + 3.0, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("death_firework", 0.0)
		Sfx.play("applause", -12.0)
		var bang: Array[Color] = [_avatar.player_color, _avatar.player_color.lightened(0.5), Color.WHITE]
		Burst.spawn(self, _at(Vector3.UP * 3.6), bang, 90, 8.0, -4.0, 0.15, 1.8).spread = 180.0
		Burst.spawn(self, _at(Vector3(1.6, 4.0, 0.4)), Burst.CONFETTI, 60, 6.0, -4.0, 0.12, 1.7).spread = 180.0
		Burst.spawn(self, _at(Vector3(-1.6, 3.9, 0.4)), Burst.FIRE, 60, 6.0, -4.0, 0.12, 1.7).spread = 180.0
		impact.emit())


## La canne des vieux music-halls : elle sort des coulisses, l'attrape par le cou et le ramene.
func _hook() -> void:
	var cane := Node3D.new()
	cane.position = Vector3(WING, NECK, 0.0)
	add_child(cane)
	var wood := Color("#d9a05b")
	var shaft := _solid(_cylinder(0.05, 0.05, WING), wood, Vector3(WING / 2.0, 0.0, 0.34), cane)
	shaft.rotation.z = PI / 2.0
	# La crosse : un demi-cercle de bouts de bois autour du cou, ouvert vers les coulisses.
	const BENDS := 12
	for i in BENDS + 1:
		var angle := PI / 2.0 + PI * i / BENDS
		var knot := _solid(_cylinder(0.05, 0.05, 0.14), wood, Vector3(cos(angle), 0.0, sin(angle)) * 0.34, cane)
		knot.basis = Basis(Quaternion(Vector3.UP, Vector3(-sin(angle), 0.0, cos(angle))))
	var upright := _avatar.global_basis
	# Tire par le cou : la tete part devant, les pieds trainent.
	var drag := func(t: float) -> void:
		var tilt := Basis(Vector3.BACK, -minf(t * 5.0, 1.0) * 1.2)
		cane.position.x = (WING + 3.0) * t * t
		_avatar.global_transform = Transform3D(tilt * upright, cane.global_position - tilt * Vector3.UP * NECK)
	_avatar.set_look(-0.9, 0.0)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("throw_whoosh", 2.0, 0.6))
	tween.tween_property(cane, "position:x", 0.0, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(Sfx.play.bind("what"))
	tween.tween_callback(_avatar.set_look.bind(0.0, 0.0))
	tween.tween_interval(0.75)
	tween.tween_callback(func() -> void:
		Sfx.play("death_rise", -4.0, 1.2)
		Sfx.play("phase_whoosh", 0.0, 1.3)
		impact.emit())
	tween.tween_method(drag, 0.0, 1.0, 0.9)
	tween.tween_callback(_vanish)


## Une boule de bowling geante traverse la scene et l'emporte.
func _bowling() -> void:
	const RADIUS := 0.8
	var ball := _prop(preload("res://assets/models/item_bowling_ball.glb").instantiate(), RADIUS * 2.0, true)
	var hit := [false]
	var roll := func(x: float) -> void:
		ball.position = Vector3(x, RADIUS, 0.0)
		ball.rotation.z = -x / RADIUS
		if x > -RADIUS and not hit[0]:
			hit[0] = true
			_avatar.name_shown = false  # le pantin part sans son pseudo
			_avatar.set_ragdoll(true, Vector3(10.0, 5.5, -0.5))
			Sfx.play("death_strike", 0.0)
			Burst.spawn(self, _at(Vector3.UP), Burst.CONFETTI, 40, 6.0)
			impact.emit()
	roll.call(-WING)
	_avatar.set_look(1.2, 0.0)
	var tween := create_tween()
	tween.tween_interval(0.2)
	tween.tween_callback(Sfx.play.bind("death_roll", 0.0))
	tween.tween_method(roll, -WING, WING + 2.0, 2.2)


## Il gonfle, decolle, et eclate en confettis de sa couleur.
func _balloon() -> void:
	var foot := _avatar.global_position
	var upright := _avatar.global_basis
	var inflate := func(t: float) -> void:
		var wobble := sin(t * 40.0) * 0.06 * t
		var fat := 1.0 + 1.9 * t + wobble
		var rise := maxf(t - 0.45, 0.0) / 0.55
		_avatar.global_transform = Transform3D(Basis(Vector3.BACK, sin(t * 9.0) * 0.25 * rise) * upright.scaled(Vector3(fat, 1.0 + 0.35 * t, fat)),
			foot + Vector3.UP * 1.3 * rise * rise)
	_avatar.set_look(0.0, 0.5)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_inflate", -2.0))
	tween.tween_method(inflate, 0.0, 1.0, 2.1)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("death_balloon_pop", 0.0)
		var scraps: Array[Color] = [_avatar.player_color, _avatar.player_color.lightened(0.35), _avatar.player_color.darkened(0.25)]
		Burst.spawn(self, _at(Vector3.UP * 2.4), scraps, 110, 8.0, -6.0, 0.2, 2.0).spread = 180.0
		impact.emit())


## Une soucoupe descend, l'aspire dans son faisceau et file par-dessus le public.
func _ufo() -> void:
	const HOVER := 3.5
	var ship := Node3D.new()
	ship.position = Vector3(6.0, 10.0, 2.0)
	add_child(ship)
	_solid(_ball(1.5, 0.7), Color("#aab2c0"), Vector3.ZERO, ship)
	_glow(_ball(0.7, 0.9), Color(0.45, 1.0, 0.9, 0.65), Vector3.UP * 0.25, ship)
	for i in 8:
		var around := Basis(Vector3.UP, TAU * i / 8.0) * Vector3(1.35, -0.08, 0.0)
		_glow(_ball(0.1, 0.2), Color("#ffe45e") if i % 2 == 0 else Color("#ff5ec4"), around, ship)
	var beam := _glow(_cylinder(1.0, 0.45, HOVER), Color(0.45, 1.0, 0.5, 0.32), Vector3.DOWN * HOVER / 2.0, ship)
	beam.visible = false
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 1.0, 0.5)
	light.light_energy = 0.0
	light.omni_range = 6.0
	light.position.y = 1.5
	add_child(light)
	var upright := _avatar.global_basis
	var foot := _avatar.global_position
	var lift := func(t: float) -> void:
		var small := lerpf(1.0, 0.25, t * t)
		_avatar.global_transform = Transform3D(Basis(Vector3.UP, t * TAU * 1.5) * Basis(Vector3.BACK, t * 0.8) * upright.scaled(Vector3.ONE * small),
			foot + Vector3.UP * (HOVER - 0.3) * t)
	_avatar.set_look(0.0, 0.9)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_ufo", -4.0))
	tween.tween_property(ship, "position", Vector3.UP * HOVER, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(func() -> void:
		beam.visible = true
		light.light_energy = 4.0
		Sfx.play("death_beam", -2.0))
	tween.tween_interval(0.3)
	tween.tween_method(lift, 0.0, 1.0, 1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_vanish()
		beam.visible = false
		light.light_energy = 0.0
		Sfx.play("phase_whoosh", 3.0, 1.5)
		impact.emit())
	tween.tween_property(ship, "rotation:x", -0.5, 0.15)
	# Jusque derriere le mur du fond (z -23 dans la salle), puis on l'enleve.
	tween.tween_property(ship, "position", Vector3(-9.0, 8.0, -32.0), 0.85).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(ship.queue_free)


## Un curseur geant le selectionne, le glisse sur la corbeille et le lache dedans.
func _recycle_bin() -> void:
	const BIN := Vector3(2.5, 0.0, 0.0)
	var bin := _prop(preload("res://assets/models/trash_bin.glb").instantiate(), 1.5)
	bin.position = BIN
	bin.scale = Vector3.ONE * 0.01
	var cursor := Sprite3D.new()
	cursor.texture = preload("res://assets/ui/cursors/arrow.svg")
	cursor.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cursor.pixel_size = 1.1 / cursor.texture.get_height()
	# La pointe de la fleche (en haut a gauche de l'image) est l'origine du noeud.
	cursor.offset = Vector2(cursor.texture.get_width(), -cursor.texture.get_height()) / 2.0
	cursor.no_depth_test = true
	cursor.position = Vector3(-4.0, 4.0, 0.0)
	add_child(cursor)
	var selection := _glow(_box(Vector3(1.0, 2.1, 0.7)), Color(0.2, 0.55, 1.0, 0.35), Vector3.UP * 1.05)
	selection.visible = false
	var click := func() -> void:
		Sfx.play("ui_click", 3.0)
		cursor.scale = Vector3.ONE * 0.75
		cursor.create_tween().tween_property(cursor, "scale", Vector3.ONE, 0.15)
	var upright := _avatar.global_basis
	var grip := Vector3(0.0, NECK, -0.3)
	# Il pend au bout du curseur, en cloche jusqu'au-dessus de la corbeille.
	var drag := func(t: float) -> void:
		var place := BIN * t + Vector3.UP * (1.7 * t + 0.9 * sin(t * PI))
		_avatar.global_transform = Transform3D(Basis(Vector3.BACK, sin(t * PI * 2.0) * 0.35) * upright, _at(place))
		cursor.position = place + grip
	_avatar.set_look(0.5, 0.5)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("window_open", 2.0))
	tween.tween_property(bin, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_property(cursor, "position", grip, 0.6).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(func() -> void:
		click.call()
		selection.visible = true)
	tween.tween_interval(0.45)
	tween.tween_callback(func() -> void:
		selection.visible = false
		_avatar.set_walking(1.0))
	tween.tween_method(drag, 0.0, 1.0, 0.9).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_interval(0.15)
	tween.tween_callback(click)
	tween.tween_property(_avatar, "global_position", _at(BIN + Vector3.UP * 0.3), 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(_avatar, "scale", Vector3.ONE * 0.35, 0.28)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("window_close", 3.0)
		Sfx.play("death_bin", -2.0)
		Burst.spawn(self, _at(BIN + Vector3.UP * 1.5), [Color.WHITE, Color(0.85, 0.88, 0.95)] as Array[Color], 25, 4.0, -7.0, 0.18, 1.2)
		impact.emit())
	tween.tween_property(bin, "scale", Vector3.ONE, 0.6).from(Vector3(1.35, 0.65, 1.35)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	tween.parallel().tween_property(cursor, "position", Vector3(-4.0, 5.0, 0.0), 0.6).set_delay(0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)


# --- Les morts : au bureau -----------------------------------------------------------

## Une imprimante tombe, l'aspire, fait un bourrage, puis l'imprime a plat sur une feuille.
func _printer() -> void:
	const SPOT := Vector3(2.3, 0.0, 0.2)
	var printer := _prop(preload("res://assets/models/printer.glb").instantiate(), 2.4)
	printer.rotation.y = PI
	var sheet := Node3D.new()
	sheet.position = SPOT + Vector3.UP * 2.3
	add_child(sheet)
	var paper := _solid(_box(Vector3(1.3, 2.1, 0.01)), Color.WHITE, Vector3(0.0, 1.05, 0.06), sheet)
	paper.visible = false
	var foot := _avatar.global_position
	var upright := _avatar.global_basis
	var suck := func(t: float) -> void:
		var pull := Basis(Vector3.FORWARD, t * 1.4) * upright.scaled(Vector3(1.0 - 0.85 * t, 1.0 - 0.6 * t, 1.0 - 0.85 * t))
		_avatar.global_transform = Transform3D(pull, foot.lerp(_at(SPOT + Vector3.UP), t))
	var jam := func(amount: float) -> void:
		printer.position = SPOT + Vector3(randf_range(-amount, amount), randf_range(0.0, amount), 0.0)
	# Il est la feuille : aplati contre elle, il la suit partout.
	var press := func() -> void:
		_avatar.global_transform = sheet.global_transform * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.04)), Vector3.ZERO)
	var feed := func(t: float) -> void:
		sheet.scale.y = maxf(t, 0.01)  # elle sort par le haut
		press.call()
	var drift := func(t: float) -> void:
		var sway := sin(t * PI * 3.0) * (1.0 - t)
		sheet.position = (SPOT + Vector3.UP * 2.3).lerp(Vector3(0.2 + sway * 0.9, 0.1, -0.6), t)
		sheet.rotation = Vector3(PI / 2.0 * minf(t * 1.4, 1.0), 0.0, sway * 0.5)
		press.call()
	_avatar.set_look(0.9, 0.4)
	var tween := create_tween()
	_slam(tween, printer, SPOT)
	tween.tween_interval(0.15)
	tween.tween_callback(Sfx.play.bind("death_rise", -6.0, 2.0))
	tween.tween_method(suck, 0.0, 1.0, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(_vanish)
	tween.tween_callback(Sfx.play.bind("death_paper_jam", 0.0))
	for i in 3:
		tween.tween_callback(func() -> void:
			Sfx.play("ui_error", -6.0, 0.7)
			Burst.spawn(self, _at(SPOT + Vector3.UP * 2.3), Burst.SMOKE, 8, 1.6, 1.0, 0.16, 0.9))
		tween.tween_method(jam, 0.09, 0.02, 0.28)
	tween.tween_callback(func() -> void:
		paper.visible = true
		_avatar.visible = true
		Sfx.play("death_printer", -2.0, 1.4)
		impact.emit())
	tween.tween_method(feed, 0.0, 1.0, 0.55)
	tween.tween_callback(Sfx.play.bind("paper_hit", 0.0, 0.7))
	tween.tween_method(drift, 0.0, 1.0, 1.3).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)


## Une agrafeuse geante lui agrafe les pieds au sol, deux fois : il vibre comme un ressort.
func _stapler() -> void:
	var stapler := _prop(preload("res://assets/models/item_stapler.glb").instantiate(), 1.5)
	stapler.position = Vector3(0.0, 8.0, 1.2)
	var upright := _avatar.global_basis
	var wobble := func(t: float) -> void:
		var bend := sin(t * 34.0) * 0.95 * pow(1.0 - t, 1.6)
		_avatar.global_basis = Basis(Vector3.BACK, bend) * Basis(Vector3.RIGHT, bend * 0.4) * upright
	_avatar.set_look(0.0, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.25)
	for i in 2:
		tween.tween_property(stapler, "position:y", 0.35, 0.22 + 0.08 * i).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(func() -> void:
			_avatar.scale.y = 0.2
			Sfx.play("thud_soft", 4.0, 0.7)
			Sfx.play("death_staple", 0.0, 0.85)
			var steel := Color("#c9ced6")
			var along := 0.12 - 0.3 * i
			_solid(_box(Vector3(0.9, 0.07, 0.07)), steel, Vector3(0.0, 0.16, along))
			for side: float in [-1.0, 1.0]:
				_solid(_box(Vector3(0.07, 0.2, 0.07)), steel, Vector3(side * 0.42, 0.08, along))
			if i == 1:
				impact.emit())
		tween.tween_property(stapler, "position:y", 2.6 if i == 0 else 9.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(_avatar, "scale:y", 1.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(Sfx.play.bind("death_boing", 0.0, 0.8))
	tween.tween_method(wobble, 0.0, 1.0, 2.4)


## La bonbonne de la fontaine a eau lui tombe dessus, se remplit, puis il part avec l'eau.
func _water_cooler() -> void:
	const RADIUS := 0.95
	const TALL := 2.8
	var bottle := Node3D.new()
	add_child(bottle)
	var glass := Color(0.6, 0.85, 1.0, 0.2)
	var plastic := Color("#2f6fd0")
	_glow(_cylinder(RADIUS, RADIUS, TALL), glass, Vector3.UP * TALL / 2.0, bottle)
	_glow(_cylinder(RADIUS, 0.32, 0.5), glass, Vector3.UP * (TALL + 0.25), bottle)
	_solid(_cylinder(0.38, 0.38, 0.35), plastic, Vector3.UP * (TALL + 0.6), bottle)
	var water := _glow(_cylinder(RADIUS * 0.96, RADIUS * 0.96, 1.0), Color(0.15, 0.5, 1.0, 0.45), Vector3.ZERO, bottle)
	var level := func(height: float) -> void:
		water.scale.y = maxf(height, 0.01)
		water.position.y = height / 2.0 + 0.02
	level.call(0.0)
	var foot := _avatar.global_position
	var upright := _avatar.global_basis
	var bob := func(height: float) -> void:
		level.call(height)
		_avatar.global_transform = Transform3D(Basis(Vector3.BACK, sin(height * 6.0) * 0.2) * upright, foot + Vector3.UP * maxf(height - 1.6, 0.0))
	# La vidange : il tourne avec le tourbillon et disparait par le fond.
	var drain := func(t: float) -> void:
		level.call(2.6 * (1.0 - t))
		_avatar.global_transform = Transform3D(Basis(Vector3.UP, t * t * 22.0) * upright.scaled(Vector3.ONE * lerpf(1.0, 0.12, t)), foot + Vector3.UP * (1.0 - t))
	_avatar.set_look(0.0, 0.8)
	var tween := create_tween()
	_slam(tween, bottle, Vector3.ZERO)
	tween.tween_callback(func() -> void:
		_avatar.set_walking(1.0)
		Sfx.play("death_bubbles", 0.0)
		var foam: Array[Color] = [Color(0.8, 0.95, 1.0), Color(0.6, 0.85, 1.0)]
		var bubbles := _stream(Burst.spawn(bottle, _at(Vector3.UP * 0.1), foam, 26, 1.6, 1.5, 0.09, 1.1), 12.0)
		bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		bubbles.emission_sphere_radius = 0.6
		bubbles.create_tween().tween_callback(bubbles.set_emitting.bind(false)).set_delay(2.0))
	tween.tween_method(bob, 0.0, 2.6, 1.2)
	tween.tween_interval(0.35)
	tween.parallel().tween_callback(Sfx.play.bind("death_flush", 0.0)).set_delay(0.35)
	tween.parallel().tween_method(drain, 0.0, 1.0, 1.2).set_delay(0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_vanish()
		water.visible = false
		Sfx.play("clicker_pop", 3.0, 0.3)
		impact.emit())
	tween.tween_interval(0.3)
	tween.tween_property(bottle, "position:y", 10.0, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)


## Une main invisible le froisse en boule de papier, le lance vers la corbeille, et rate.
func _crumple() -> void:
	const BIN := Vector3(2.9, 0.0, -0.2)
	const RIM := Vector3(2.55, 1.6, -0.2)
	var bin := _prop(preload("res://assets/models/trash_bin.glb").instantiate(), 1.3)
	bin.position = BIN
	var ball := _prop(preload("res://assets/models/paper_ball.glb").instantiate(), 0.8, true)
	for mesh: MeshInstance3D in ball.find_children("*", "MeshInstance3D", true, false):
		var tint := StandardMaterial3D.new()
		tint.albedo_color = _avatar.player_color.lightened(0.35)
		mesh.material_override = tint
	ball.visible = false
	var upright := _avatar.global_basis
	var tween := create_tween()
	tween.tween_property(bin, "scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.01).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var folds: Array[Vector3] = [Vector3(1.25, 0.8, 0.7), Vector3(0.6, 0.85, 1.2), Vector3(1.0, 0.5, 0.6), Vector3(0.55, 0.5, 0.8), Vector3(0.4, 0.3, 0.4)]
	tween.tween_callback(Sfx.play.bind("death_paper", 0.0))
	for i in folds.size():
		tween.tween_callback(func() -> void:
			var twist := Basis.from_euler(Vector3(0.35, 0.8, -0.5) * sin(i * 2.3 + 1.0))
			_avatar.global_transform = Transform3D(twist * upright.scaled(folds[i]), _at(Vector3.UP * 0.18 * i)))
		tween.tween_interval(0.17)
	tween.tween_callback(func() -> void:
		_vanish()
		ball.visible = true
		ball.position.y = 1.2)
	tween.tween_property(ball, "scale", Vector3.ONE, 0.25).from(Vector3.ONE * 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_interval(0.15)
	tween.tween_callback(func() -> void:
		Sfx.play("throw_whoosh", 2.0, 0.9)
		ball.create_tween().tween_property(ball, "rotation", Vector3(3.0, 5.0, -14.0), 1.7))
	_arc(tween, ball, Vector3.UP * 1.2, RIM, 1.7, 0.75)
	tween.tween_callback(func() -> void:
		Sfx.play("death_bin", -2.0, 1.2)
		Sfx.play("boo", -8.0)
		impact.emit())
	tween.tween_property(bin, "rotation:z", 0.0, 0.6).from(-0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	_arc(tween.parallel(), ball, RIM, Vector3(1.2, 0.4, -1.1), 0.5, 0.5)
	_arc(tween, ball, Vector3(1.2, 0.4, -1.1), Vector3(0.1, 0.4, -1.5), 0.18, 0.45)


## Quatre cloisons tombent autour de lui, puis un couvercle : le colis est expedie.
func _cubicle() -> void:
	const SIDE := 1.9
	const TALL := 2.3
	const QUARTERS: Array[int] = [2, 1, 3, 0, 0]  # le devant (-Z) en dernier, puis le couvercle
	const LOOKS: Array[float] = [-0.9, 0.9, 0.0, 0.0, 0.0]
	var tape := Color("#f2c14e")
	var box := Node3D.new()
	add_child(box)
	var tween := create_tween()
	_avatar.set_look(0.9, 0.3)
	for i in 5:
		var lid := i == 4
		var turn := Basis(Vector3.UP, PI / 2.0 * QUARTERS[i])
		var rest := Vector3.UP * TALL if lid else turn * Vector3.FORWARD * SIDE / 2.0
		var panel := Node3D.new()
		panel.basis = turn
		panel.position = rest + Vector3.UP * 9.0
		box.add_child(panel)
		if lid:
			_solid(_box(Vector3(SIDE + 0.15, 0.1, SIDE + 0.15)), Color("#8a93a6"), Vector3.ZERO, panel)
			_solid(_box(Vector3(0.3, 0.02, SIDE + 0.17)), tape, Vector3.UP * 0.06, panel)
		else:
			_solid(_box(Vector3(SIDE, TALL, 0.08)), Color("#5f7396"), Vector3.UP * TALL / 2.0, panel)
			_solid(_box(Vector3(SIDE + 0.06, 0.1, 0.12)), Color("#c9ced6"), Vector3.UP * (TALL - 0.05), panel)
			_solid(_box(Vector3(0.3, TALL * 0.3, 0.1)), tape, Vector3.UP * TALL * 0.82, panel)
		tween.tween_property(panel, "position", rest, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(func() -> void:
			Sfx.play("death_slam", 0.0, 1.5 - 0.15 * i)
			_avatar.set_look(LOOKS[i], 0.2)
			if lid:
				_vanish()
				impact.emit())
		tween.tween_interval(0.1)
	var struggle := func(t: float) -> void:
		box.rotation = Vector3(sin(t * 40.0), 0.0, cos(t * 31.0)) * 0.05 * (1.0 - t)
	tween.tween_method(struggle, 0.0, 1.0, 0.9)
	tween.tween_callback(Sfx.play.bind("phase_whoosh", 3.0, 0.9))
	tween.tween_property(box, "position:x", -1.0, 0.2).set_ease(Tween.EASE_OUT)
	tween.tween_property(box, "position:x", WING + 3.0, 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)


## Il se fige en plein geste, bugue, vire au bleu et tombe en pixels.
func _blue_screen() -> void:
	var blue := Color("#0078d7")
	var own := _avatar.player_color
	var foot := _avatar.global_position
	var upright := _avatar.global_basis
	_avatar.set_frozen(true)
	var glitch := func(t: float) -> void:
		var step := int(t * 14.0)
		var jump := Vector3(sin(step * 12.9), 0.0, cos(step * 7.3)) * 0.22 if step % 2 else Vector3.ZERO
		_avatar.global_transform = Transform3D(upright.scaled(Vector3(1.0 + absf(jump.x) * 3.0, 1.0 - absf(jump.z), 1.0)), foot + jump)
		_avatar.player_color = blue if step % 3 == 1 else own
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("ui_error", 2.0))
	tween.tween_interval(0.6)
	tween.tween_callback(Sfx.play.bind("death_glitch", -10.0))
	tween.tween_method(glitch, 0.0, 1.0, 1.1)
	tween.tween_callback(func() -> void:
		_avatar.global_transform = Transform3D(upright, foot)
		_avatar.player_color = blue
		_avatar.emoji = "cold"
		_avatar.set_hat(&"")
		Sfx.play("ui_shutdown", 3.0, 0.8))
	tween.tween_interval(1.0)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("death_glass", 0.0)
		var pixels: Array[Color] = [blue, blue.lightened(0.35), Color.WHITE]
		for height: float in [0.5, 1.0, 1.6]:
			var burst := Burst.spawn(self, _at(Vector3.UP * height), pixels, 60, 3.5, -9.0, 0.13, 1.4)
			burst.angle_max = 0.0  # des carres bien droits, comme a l'ecran
			burst.angular_velocity_min = 0.0
			burst.angular_velocity_max = 0.0
		impact.emit())


## La touche Retour arriere, geante, l'efface de la tete aux pieds.
func _backspace() -> void:
	const PRESSES := 7
	var key := Node3D.new()
	key.position = Vector3(-2.1, 0.55, -0.1)
	key.rotation.x = -0.85  # tournee vers la salle
	add_child(key)
	var ink := Color("#2d2f36")
	_solid(_box(Vector3(1.9, 0.35, 1.4)), ink, Vector3.ZERO, key)
	var cap := _solid(_box(Vector3(1.65, 0.4, 1.15)), Color("#eceef2"), Vector3.UP * 0.4, key)
	# La fleche, vers lui.
	_solid(_box(Vector3(0.85, 0.02, 0.12)), ink, Vector3.UP * 0.21, cap)
	for side: float in [-1.0, 1.0]:
		var barb := _solid(_box(Vector3(0.42, 0.02, 0.12)), ink, Vector3(0.3, 0.21, side * 0.14), cap)
		barb.rotation.y = side * PI / 4.0
	_avatar.name_shown = false
	_avatar.set_look(-0.9, 0.0)
	var tween := create_tween()
	tween.tween_property(key, "scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.01).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_interval(0.35)
	for i in PRESSES:
		tween.tween_property(cap, "position:y", 0.22, 0.06)
		tween.tween_callback(func() -> void:
			var height := 2.0 * (1.0 - float(i + 1) / PRESSES)
			_avatar.set_hat(&"")
			_avatar.cut_above(global_position.y + height)
			if height < NECK:
				_avatar.mic_shown = false
			Sfx.play("key_type_%d" % (i % 3 + 1), 10.0, 0.6)
			var bits: Array[Color] = [_avatar.player_color, Color.WHITE]
			Burst.spawn(self, _at(Vector3.UP * (height + 0.15)), bits, 14, 2.2, -5.0, 0.09, 0.7)
			if i == PRESSES - 1:
				_vanish()
				Sfx.play("death_poof", 0.0)
				impact.emit())
		tween.tween_property(cap, "position:y", 0.4, 0.08)
		tween.tween_interval(0.2)
	tween.tween_interval(0.4)
	tween.tween_property(key, "scale", Vector3.ONE * 0.01, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(key.hide)


# --- Les morts : sur scene -----------------------------------------------------------

## Un rideau se referme autour de lui et l'essore. Quand il se rouvre, il ne reste que son chapeau.
func _curtain() -> void:
	const FOLDS := 40
	const TALL := 2.7
	var curtain := Node3D.new()
	add_child(curtain)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.02
	ring.outer_radius = 1.12
	_solid(ring, Color("#e0b84f"), Vector3.UP * TALL, curtain)
	var folds: Array[MeshInstance3D] = []
	for i in FOLDS:
		folds.append(_solid(_cylinder(0.12, 0.09, TALL), Color("#a3122a") if i % 2 else Color("#c21f3a"), Vector3.ZERO, curtain))
	var hang := func(part: float, radius: float) -> void:  # part du cercle couverte
		for i in FOLDS:
			var angle := PI / 2.0 + (float(i) / (FOLDS - 1) - 0.5) * TAU * part
			folds[i].position = Vector3(cos(angle) * radius, TALL / 2.0, sin(angle) * radius)
	var wring := func(t: float) -> void:
		curtain.rotation.y = sin(t * PI) * 2.5
		hang.call(1.0, 1.05 - 0.6 * sin(t * PI) + sin(t * 40.0) * 0.04)
	hang.call(0.1, 1.05)
	var hat := _left_behind()
	hat.visible = false
	var tween := create_tween()
	_slam(tween, curtain, Vector3.ZERO)
	tween.tween_callback(Sfx.play.bind("death_curtain", 0.0))
	tween.tween_method(hang.bind(1.05), 0.1, 1.0, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("what", 2.0, 1.2)
		Sfx.play("death_wring", 0.0))
	tween.tween_method(wring, 0.0, 1.0, 1.0)
	tween.tween_callback(func() -> void:
		hat.visible = true
		Sfx.play("death_curtain", 0.0, 1.2))
	tween.tween_method(hang.bind(1.05), 1.0, 0.1, 0.45).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		Sfx.play("reveal_sting", -6.0)
		impact.emit())
	tween.tween_property(hat, "scale", Vector3.ONE, 0.5).from(Vector3(1.4, 0.5, 1.4)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


## Une loupe concentre le projecteur sur lui : il fume, noircit et tombe en cendres.
func _magnifier() -> void:
	const HEAD := Vector3(0.0, 1.6, 0.0)
	const REST := Vector3(-1.3, 3.5, -1.5)
	const AWAY := Vector3(-7.3, 7.5, -1.5)
	var glass := Node3D.new()
	glass.position = REST
	add_child(glass)
	glass.look_at(_at(HEAD), Vector3.UP)
	var reach := REST.distance_to(HEAD)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.72
	ring.outer_radius = 0.9
	_solid(ring, Color("#3a3d46"), Vector3.ZERO, glass).rotation.x = PI / 2.0
	_glow(_cylinder(0.75, 0.75, 0.03), Color(0.75, 0.92, 1.0, 0.3), Vector3.ZERO, glass).rotation.x = PI / 2.0
	_solid(_cylinder(0.1, 0.13, 1.5), Color("#8a4b2a"), Vector3.RIGHT * 1.55, glass).rotation.z = PI / 2.0
	var beam := _glow(_cylinder(0.05, 0.7, reach), Color(1.0, 0.9, 0.35, 0.2), Vector3.FORWARD * reach / 2.0, glass)
	beam.rotation.x = PI / 2.0
	beam.visible = false
	glass.position = AWAY
	var own := _avatar.player_color
	var foot := _avatar.global_position
	var burn := func(t: float) -> void:
		_avatar.player_color = own.lerp(Color(0.04, 0.04, 0.05), t)
		_avatar.global_position = foot + Vector3(randf_range(-0.05, 0.05), 0.0, randf_range(-0.05, 0.05)) * t
	_avatar.set_look(-0.5, 0.7)
	var tween := create_tween()
	tween.tween_property(glass, "position", REST, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(func() -> void:
		beam.visible = true
		_avatar.set_walking(1.0)
		Sfx.play("death_sizzle", 0.0)
		var smoke := _stream(Burst.spawn(self, _at(Vector3.UP * 1.9), Burst.SMOKE, 30, 1.4, 1.5, 0.16, 1.1), 25.0)
		create_tween().tween_callback(smoke.set_emitting.bind(false)).set_delay(1.7))
	tween.tween_method(burn, 0.0, 1.0, 1.7)
	tween.tween_callback(func() -> void:
		_vanish()
		beam.visible = false
		_solid(_cylinder(0.55, 0.04, 0.35), Color("#2b2b2e"), Vector3.UP * 0.17)
		var ash: Array[Color] = [Color("#2b2b2e"), Color("#4a4a4f"), Color("#6c6c72")]
		Burst.spawn(self, _at(Vector3.UP * 0.9), ash, 90, 2.5, -5.0, 0.1, 1.2)
		Sfx.play("death_poof", 0.0, 0.8)
		impact.emit())
	tween.tween_interval(0.5)
	tween.tween_property(glass, "position", AWAY, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)


## L'ecran geant l'aspire : il finit en bonhomme dessine sur le tableau, chez tout le monde.
func _doodle() -> void:
	const SPOT := Vector2(0.62, 0.5)  # sur le tableau, de 0 a 1 (l'ecran fait 16 x 7 m)
	var target := _screen_center() + Vector3((0.5 - SPOT.x) * 16.0, (0.5 - SPOT.y) * 7.0, -0.1)
	var foot := _avatar.global_position
	var upright := _avatar.global_basis
	# Il court vers la salle, mais recule quand meme.
	var resist := func(t: float) -> void:
		_avatar.global_transform = Transform3D(Basis(Vector3.RIGHT, 0.55 * t) * upright, foot + Vector3.BACK * 1.2 * t * t)
	var suck := func(t: float) -> void:
		var spin := Basis(Vector3.BACK, t * 9.0) * Basis(Vector3.RIGHT, 0.55) * upright.scaled(Vector3.ONE * lerpf(1.0, 0.3, t))
		_avatar.global_transform = Transform3D(spin, (foot + Vector3.BACK * 1.2).lerp(target, t) + Vector3.UP * sin(t * PI) * 1.2)
	_avatar.set_walking(1.0)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_vacuum", -4.0))
	tween.tween_method(resist, 0.0, 1.0, 1.1)
	tween.tween_callback(Sfx.play.bind("death_rise", -4.0, 1.35))
	tween.tween_method(suck, 0.0, 1.0, 0.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_vanish()
		Sfx.play("popup", 4.0, 0.7)
		impact.emit())
	tween.tween_interval(0.2)
	tween.tween_callback(Sfx.play.bind("marker_draw_loop", -4.0))
	for line in _stick_figure(SPOT):
		# Le signal seul : chaque machine dessine le sien, rien a envoyer.
		tween.tween_callback(func() -> void: Game.whiteboard_stroke.emit(line, 0, 10.0, true))
		tween.tween_interval(0.13)


## Les traits d'un bonhomme triste, autour de `center` (coordonnees du tableau, 0 a 1).
static func _stick_figure(center: Vector2) -> Array[PackedVector2Array]:
	const ASPECT := 1920.0 / 840.0
	var arc := func(middle: Vector2, radius: float, from: float, to: float) -> Array:
		return range(17).map(func(i: int) -> Vector2: return middle + Vector2.from_angle(lerpf(from, to, i / 16.0)) * radius)
	var lines: Array[PackedVector2Array] = []
	for line: Array in [
		arc.call(Vector2(0.0, -0.22), 0.1, 0.0, TAU),
		[Vector2(0.0, -0.12), Vector2(0.0, 0.1)],
		[Vector2(-0.14, -0.12), Vector2(0.0, -0.04), Vector2(0.14, -0.12)],
		[Vector2(-0.1, 0.28), Vector2(0.0, 0.1), Vector2(0.1, 0.28)],
		[Vector2(-0.04, -0.25), Vector2(-0.04, -0.23)],
		[Vector2(0.04, -0.25), Vector2(0.04, -0.23)],
		arc.call(Vector2(0.0, -0.15), 0.045, PI * 1.15, PI * 1.85),
	]:
		lines.append(PackedVector2Array(line.map(func(point: Vector2) -> Vector2: return center + point * Vector2(1.0 / ASPECT, 1.0))))
	return lines


# --- Les morts : dessin anime ----------------------------------------------------------

## Il glisse sur une peau de banane, s'envole et traverse l'ecran geant : il y laisse sa silhouette.
func _banana() -> void:
	const PEEL := Vector3(0.0, 0.0, -0.1)
	var peel := _prop(preload("res://assets/models/banana.glb").instantiate(), 0.45)  # peau de 0.115 m de haut : environ 1.1 m de large, comme avant
	var screen := _screen_center()
	var hole := Vector3(clampf(global_position.x, -6.0, 6.0), screen.y - 0.6, screen.z - 0.08) - global_position
	var upright := _avatar.global_basis
	var fly := func(t: float) -> void:
		# Il tourne autour de son ventre, pas de ses pieds.
		var spin := Basis(Vector3.RIGHT, -t * TAU * 2.0)
		_avatar.global_transform = Transform3D(spin * upright, _at(Vector3.UP.lerp(hole, t) + Vector3.UP * 2.4 * t * (1.0 - t)) - spin * Vector3.UP)
	var tween := create_tween()
	_arc(tween, peel, Vector3(1.5, 4.0, -5.0), PEEL, 1.0, 0.5)
	tween.tween_callback(Sfx.play.bind("splat_1", -4.0, 1.5))
	tween.tween_callback(_avatar.set_walking.bind(1.0))
	tween.tween_interval(0.55)
	tween.tween_callback(Sfx.play.bind("death_rise", -2.0, 1.2))
	_arc(tween, peel, PEEL, Vector3(1.6, 0.0, -2.2), 1.2, 0.8)
	tween.parallel().tween_method(fly, 0.0, 1.0, 0.9)
	tween.tween_callback(func() -> void:
		_vanish()
		var gap := Node3D.new()
		gap.position = hole
		gap.scale = Vector3(1.5, 1.5, 0.02)
		add_child(gap)
		_glow(_ball(0.3, 0.6), Color.BLACK, Vector3.UP * 0.75, gap)
		_glow(_ball(0.27, 1.1), Color.BLACK, Vector3.ZERO, gap)
		for side: float in [-1.0, 1.0]:
			for limb: Array in [[Vector2(0.1, 0.3), Vector2(0.8, 0.75)], [Vector2(0.1, -0.4), Vector2(0.55, -1.15)]]:
				var from := Vector3(limb[0].x * side, limb[0].y, 0.0)
				var to := Vector3(limb[1].x * side, limb[1].y, 0.0)
				_glow(_cylinder(0.1, 0.1, from.distance_to(to) + 0.1), Color.BLACK, (from + to) / 2.0, gap) \
						.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))
		var shards: Array[Color] = [Color.WHITE, Color(0.8, 0.88, 1.0), Color("#2d2f36")]
		Burst.spawn(self, _at(hole + Vector3.FORWARD * 0.3), shards, 90, 6.0, -9.0, 0.2, 1.6)
		Sfx.play("death_crash", 0.0)
		impact.emit())


## Le dernier lancer du public : une tomate de trois metres. Son chapeau retombe au milieu.
func _giant_tomato() -> void:
	var tomato := _prop(preload("res://assets/models/tomato.glb").instantiate(), 3.0, true)
	var shade := _glow(_cylinder(1.6, 1.6, 0.01), Color(0.0, 0.0, 0.0, 0.5), Vector3.UP * 0.02)
	var hat := _left_behind()
	hat.visible = false
	_avatar.set_look(0.0, 0.5)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_bomb", -4.0))
	_arc(tween, tomato, Vector3(0.0, 2.0, -18.0), Vector3.UP * 0.9, 3.6, 1.3)
	tween.parallel().tween_property(tomato, "rotation:x", TAU, 1.3)
	tween.parallel().tween_property(shade, "scale", Vector3.ONE, 1.3).from(Vector3(0.1, 1.0, 0.1))
	tween.tween_callback(func() -> void:
		_vanish()
		shade.hide()
		tomato.hide()
		hat.visible = true
		hat.position.y = 9.0
		var splat := _prop(preload("res://assets/models/tomato_splat.glb").instantiate(), 0.14)
		splat.create_tween().tween_property(splat, "scale", Vector3.ONE, 0.5).from(Vector3(0.2, 3.0, 0.2)) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		Burst.spawn(self, _at(Vector3.UP * 0.8), Burst.JUICE, 130, 9.0, -11.0, 0.24, 1.6)
		Sfx.play("death_splat", 0.0, 0.8)
		Sfx.play("splat_1", 3.0, 0.5)
		impact.emit())
	tween.tween_interval(0.35)
	tween.tween_property(hat, "position:y", 0.1, 0.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(Sfx.play.bind("splat_2", -2.0, 1.5))


## Un canon arrive, il s'y glisse, la meche brule : il part au-dessus du public.
func _cannon() -> void:
	const SPOT := Vector3(2.2, 0.0, 0.4)
	const SEAT := Vector3(0.0, 0.35, 0.0)  # au fond du canon, la tete depasse
	var cannon := Node3D.new()
	cannon.position = SPOT + Vector3.RIGHT * 12.0
	add_child(cannon)
	var barrel := Node3D.new()
	barrel.position.y = 0.75
	barrel.rotation.x = -0.75  # la gueule vers la salle
	cannon.add_child(barrel)
	var iron := Color("#2f3138")
	var brass := Color("#e0b84f")
	_solid(_cylinder(0.55, 0.45, 1.9), iron, Vector3.UP * 0.5, barrel)
	_solid(_ball(0.55, 1.1), iron, Vector3.DOWN * 0.45, barrel)
	_solid(_cylinder(0.53, 0.53, 0.16), brass, Vector3.UP * 1.37, barrel)
	_glow(_cylinder(0.42, 0.42, 0.02), Color.BLACK, Vector3.UP * 1.46, barrel)  # la gueule
	for side: float in [-1.0, 1.0]:
		var wheel := _solid(_cylinder(0.6, 0.6, 0.16), Color("#8a4b2a"), Vector3(side * 0.68, 0.6, 0.0), cannon)
		wheel.rotation.z = PI / 2.0
		_solid(_cylinder(0.18, 0.18, 0.2), brass, Vector3.ZERO, wheel)
	var upright := _avatar.global_basis
	var hop := func(t: float) -> void:
		var place := global_position.lerp(barrel.to_global(SEAT), t) + Vector3.UP * 8.0 * t * (1.0 - t)
		_avatar.global_transform = Transform3D(Basis(Vector3.BACK, -t * TAU) * upright, place)
	var fly := func(t: float) -> void:
		var away := (SPOT + Vector3(0.0, 2.2, -1.2)).lerp(Vector3(-2.0, 4.0, -23.0), t) + Vector3.UP * 9.0 * t * (1.0 - t)
		_avatar.global_transform = Transform3D(Basis(Vector3.RIGHT, -1.2 - t * 14.0), _at(away))
	_avatar.set_look(0.9, 0.0)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_roll", -4.0, 1.5))
	tween.tween_property(cannon, "position", SPOT, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(Sfx.play.bind("death_boing", -2.0, 1.3))
	tween.tween_method(hop, 0.0, 1.0, 0.5)
	tween.tween_callback(func() -> void:
		_avatar.global_transform = barrel.global_transform * Transform3D(Basis.IDENTITY, SEAT)
		Sfx.play("death_fuse", -4.0)
		var fuse := _stream(Burst.spawn(barrel, barrel.to_global(Vector3(0.0, -0.6, 0.55)), Burst.FIRE, 24, 1.8, -2.0, 0.07, 0.35), 80.0)
		fuse.create_tween().tween_callback(fuse.queue_free).set_delay(1.0))
	for i in 5:
		tween.tween_callback(Sfx.play.bind("countdown_tick", 2.0, 1.0 + 0.12 * i))
		tween.tween_interval(0.2)
	tween.tween_callback(func() -> void:
		var mouth := barrel.to_global(Vector3.UP * 1.6)
		Burst.spawn(self, mouth, Burst.FIRE, 50, 6.0, 0.0, 0.2, 0.6)
		Burst.spawn(self, mouth, Burst.SMOKE, 60, 5.0, 0.5, 0.26, 1.4)
		Sfx.play("death_cannon", 0.0)
		impact.emit())
	tween.tween_property(cannon, "position:z", SPOT.z, 0.5).from(SPOT.z + 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_callback(Sfx.play.bind("death_fall", -12.0)).set_delay(0.3)
	tween.parallel().tween_method(fly, 0.0, 1.0, 1.1)
	tween.tween_callback(_vanish)


## Un pigeon geant se pose, toise le public, l'attrape par la tete et s'envole.
func _pigeon() -> void:
	const PERCH := Vector3(1.5, 0.0, 0.5)
	const BEAK := Vector3(0.0, -0.05, -0.85)
	var gray := Color("#8d97a8")
	var pink := Color("#ff8f6b")
	var bird := Node3D.new()
	add_child(bird)
	_solid(_ball(0.75, 1.5), gray, Vector3.UP * 1.25, bird).scale.z = 1.45
	_solid(_box(Vector3(0.7, 0.08, 1.0)), gray.darkened(0.35), Vector3(0.0, 1.3, 1.4), bird).rotation.x = 0.25
	_solid(_cylinder(0.45, 0.26, 0.9), Color("#3f8f7a"), Vector3(0.0, 2.0, -0.75), bird)
	var head := _solid(_ball(0.4, 0.8), Color("#6f7f97"), Vector3(0.0, 2.55, -0.8), bird)
	_solid(_cylinder(0.13, 0.0, 0.5), Color("#f2b04e"), Vector3(0.0, -0.05, -0.58), head).rotation.x = -PI / 2.0
	var wings: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		_solid(_cylinder(0.06, 0.06, 0.7), pink, Vector3(side * 0.3, 0.35, 0.0), bird)
		_solid(_box(Vector3(0.3, 0.06, 0.45)), pink, Vector3(side * 0.3, 0.03, -0.1), bird)
		_solid(_ball(0.15, 0.3), Color("#ff9a3c"), Vector3(side * 0.3, 0.1, -0.2), head)
		_solid(_ball(0.08, 0.16), Color.BLACK, Vector3(side * 0.4, 0.11, -0.27), head)
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.6, 1.6, 0.1)
		bird.add_child(wing)
		_solid(_ball(0.6, 1.2), gray.darkened(0.15), Vector3(side * 0.95, 0.0, 0.1), wing).scale = Vector3(1.7, 0.1, 1.0)
		wings.append(wing)
	var flap := func(turns: float) -> void:
		wings[0].rotation.z = -sin(turns * TAU) * 0.9
		wings[1].rotation.z = sin(turns * TAU) * 0.9
	var upright := _avatar.global_basis
	var carry := func(t: float) -> void:
		# Jusque derriere le mur du fond (z -23 dans la salle).
		bird.position = PERCH.lerp(Vector3(-7.0, 7.5, -32.0), t * t) + Vector3.UP * 1.5 * t
		bird.rotation.y = lerpf(1.25, 0.4, minf(t * 2.0, 1.0))
		flap.call(t * 5.0)
		var swing := Basis(Vector3.BACK, sin(t * 16.0) * 0.35) * upright
		_avatar.global_transform = Transform3D(swing, head.to_global(BEAK) - swing * Vector3.UP * 1.8)
	_avatar.set_look(0.9, 0.6)
	var tween := create_tween()
	tween.tween_callback(Sfx.play.bind("death_wings", 0.0))
	tween.tween_property(bird, "position", PERCH, 0.8).from(Vector3(7.0, 8.0, 3.0)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_method(flap, 0.0, 3.0, 0.8)
	tween.tween_callback(func() -> void:
		wings[0].rotation.z = 1.35  # repliees
		wings[1].rotation.z = -1.35
		Sfx.play("thud_soft", 4.0, 0.7))
	# Il tourne la tete par a-coups, comme un vrai.
	for turn: float in [0.9, -0.7, 0.0]:
		tween.tween_property(head, "rotation:y", turn, 0.08)
		tween.tween_callback(Sfx.play.bind("death_coo", 0.0, 1.0 + 0.1 * turn))
		tween.tween_interval(0.27)
	tween.tween_property(bird, "rotation:y", 1.25, 0.14)
	tween.tween_callback(func() -> void:
		_avatar.set_walking(1.0)
		Sfx.play("death_gulp", -2.0)
		Sfx.play("death_wings", 0.0, 0.8)
		impact.emit())
	tween.tween_method(carry, 0.0, 1.0, 1.8)
	tween.tween_callback(_vanish)
	tween.tween_callback(bird.queue_free)
