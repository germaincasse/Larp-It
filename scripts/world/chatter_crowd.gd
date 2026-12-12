class_name ChatterCrowd
extends Node3D
## Spectateurs Twitch dans la salle (stage_phase), assez legers pour remplir tous les sieges
## libres. Ils ont le meme corps que les joueurs (bonhomme baton et tete emoji), mais sans la
## logique d'un Avatar (squelette, animations, nom qui s'ecarte...) : un Avatar assis est
## fige une fois en maillages fixes (_bake_template), dessines par MultiMesh (un appel de
## dessin pour tous les corps, un pour toutes les tetes ; emojis dans un atlas). Chacun a son
## pseudo au-dessus de la tete, precede de l'image de sa chaine s'il y en a plusieurs.
## Quand un spectateur ecrit, il saute et son message sort de lui en montant puis s'efface.
##
## Sans Twitch, la salle ne restait pas vide (retour du 2026-12-01) : des figurants anonymes
## (seat_extra : sans nom ni image, rien a dire ni a lancer) occupent une partie des sieges.
## Un spectateur Twitch qui s'assoit a leur place les remplace ; quand il s'en va, le
## figurant revient.

## Espace entre le haut de la tete et le pseudo, en metres.
const NAME_GAP := 0.14
## Meme style que les noms des Avatar (Inter gras, contour sombre de la couleur), un peu plus petit.
const NAME_FONT_SIZE := 64
const NAME_PIXEL_SIZE := 0.002
const NAME_OUTLINE := 16
## Espace entre l'image de la chaine et le pseudo, en metres.
const ICON_GAP := 0.025
## Saut d'un spectateur qui ecrit : duree (s) et hauteur (m).
const JUMP_TIME := 0.45
const JUMP_HEIGHT := 0.3
## Bulle d'un message : duree de vie (s), montee (m), duree du fondu final (s).
const BUBBLE_TIME := 3.5
const BUBBLE_RISE := 0.9
const BUBBLE_FADE := 1.2
const BUBBLE_FONT_SIZE := 48
const BUBBLE_WIDTH := 700.0  ## en pixels de police
const BUBBLE_MAX_CHARS := 80
const BUBBLE_EMOTE_HEIGHT := 0.22
## Bulles a l'ecran au plus (chat tres rapide) : les suivantes sont sautees.
const MAX_BUBBLES := 60
## Une case de l'atlas des emojis, en pixels ; 4 colonnes.
const ATLAS_CELL := 256
const ATLAS_COLUMNS := 4
## Spectateur renverse par un objet lance : il bascule de KNOCK_ANGLE (radians) en
## KNOCK_FALL s, reste KNOCK_HOLD s, puis se redresse en KNOCK_RISE s.
const KNOCK_ANGLE := 1.2
const KNOCK_FALL := 0.18
const KNOCK_HOLD := 1.4
const KNOCK_RISE := 0.5
## Le public vit un peu : toutes les LOOK_INTERVAL s, un spectateur tourne la tete (jusqu'a
## LOOK_RANGE radians de chaque cote) en LOOK_TIME s (retour du test du 2026-12-06).
const LOOK_INTERVAL := 0.3
const LOOK_RANGE := 0.7
const LOOK_TIME := 0.5
## Une instance a echelle nulle n'est pas dessinee : siege vide.
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

## Avatar assis fige (partage par toutes les salles) : maillages et place sur le siege.
static var _body_mesh: Mesh
static var _head_mesh: Mesh
static var _body_place: Transform3D
static var _head_place: Transform3D
static var _head_top := 1.5
static var _head_radius := 0.25
static var _atlas: Texture2D

## Sieges (repere global), un spectateur possible par siege.
var _seats: Array[Transform3D] = []
var _body: MultiMesh
var _head: MultiMesh
## Index de siege -> Label3D du pseudo (son Sprite3D "Icon" en enfant) : les sieges occupes.
var _labels: Dictionary = {}
## Index de siege -> temps ecoule depuis le debut de son saut.
var _jumps: Dictionary = {}
## Index de siege -> [temps ecoule, axe de bascule dans le repere du siege] : renverses.
var _knocks: Dictionary = {}
## Index de siege -> rotation de la tete (radians) ; et ceux qui tournent : [depart, arrivee, temps].
var _head_yaw: Dictionary = {}
var _looks: Dictionary = {}
var _look_timer := 0.0
## Index de siege -> [couleur, index dans Emojis.FACES] du figurant anonyme de ce siege.
var _extras: Dictionary = {}
var _bubbles := 0
var _font := FontVariation.new()


func _init() -> void:
	top_level = true  # les sieges sont en repere global
	_font.base_font = preload("res://assets/fonts/Inter-Variable.ttf")
	_font.variation_opentype = {2003265652: 780}  # "wght", comme avatar.tscn
	set_process(false)


## A attendre (await) avant seat() : la premiere fois, un Avatar est pose quelques images.
func setup(seats: Array[Transform3D]) -> void:
	_seats = seats
	if _body_mesh == null:
		await _bake_template()
	if _atlas == null:
		_atlas = _emoji_atlas()
	var body_material := ShaderMaterial.new()
	body_material.shader = preload("res://assets/shaders/crowd_body.gdshader")
	var head_material := ShaderMaterial.new()
	head_material.shader = preload("res://assets/shaders/crowd_head.gdshader")
	head_material.set_shader_parameter(&"atlas", _atlas)
	head_material.set_shader_parameter(&"grid", Vector2(ATLAS_COLUMNS, ceili(Emojis.FACES.size() / float(ATLAS_COLUMNS))))
	_body = _multimesh(_body_mesh, body_material, false)
	_head = _multimesh(_head_mesh, head_material, true)
	set_process(true)  # le public tourne la tete en permanence (_turn_heads)


func seat_count() -> int:
	return _seats.size()


func is_seated(index: int) -> bool:
	return _labels.has(index)


## Assoit un spectateur sur le siege `index` : sa couleur, un emoji tire de son pseudo.
func seat(index: int, author: String, color: Color, icon: Texture2D) -> void:
	_dress(index, color, posmod(author.hash(), Emojis.FACES.size()))
	clear_name(index)
	var label := _label(author, NAME_FONT_SIZE, color.darkened(0.55))
	# Comme les Avatar : cache tout pres de la camera.
	label.visibility_range_begin = 2.5
	label.visibility_range_begin_margin = 0.3
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(label)
	_labels[index] = label
	_place(index, 0.0)
	set_icon(index, icon)


## D'ou part un objet lance par le spectateur du siege `index` : juste au-dessus de sa tete.
func throw_origin(index: int) -> Vector3:
	return _seats[index] * Vector3(0.0, _head_top + 0.1, 0.0)


## throw_origin d'un spectateur au hasard (figurant ou Twitch) a moins de `reach` metres de
## `target`. Vector3.INF s'il n'y a personne.
func random_origin(target: Vector3, reach: float) -> Vector3:
	var near := range(_seats.size()).filter(func(index: int) -> bool:
		return (is_seated(index) or _extras.has(index)) and _seats[index].origin.distance_to(target) < reach)
	return throw_origin(near.pick_random()) if not near.is_empty() else Vector3.INF


## Figurant anonyme sur le siege `index` : ni nom, ni image de chaine. Un spectateur
## Twitch deja assis la garde ; le figurant reviendra quand il partira (clear_seat).
func seat_extra(index: int, color: Color, emoji_index: int) -> void:
	_extras[index] = [color, posmod(emoji_index, Emojis.FACES.size())]
	if not is_seated(index):
		_dress(index, color, _extras[index][1])
		_place(index, 0.0)


func extra_count() -> int:
	return _extras.size()


## Libere le siege `index` d'un spectateur Twitch : son figurant reprend la place s'il y en a un.
func clear_seat(index: int) -> void:
	_jumps.erase(index)
	_looks.erase(index)
	_head_yaw.erase(index)
	_knocks.erase(index)
	clear_name(index)
	if _extras.has(index):
		_dress(index, _extras[index][0], _extras[index][1])
		_place(index, 0.0)
		return
	_body.set_instance_transform(index, HIDDEN)
	_head.set_instance_transform(index, HIDDEN)


## Quelques figurants sautent de joie (l'orateur vient d'etre touche) : le meme petit saut
## que pour un message, au plus `count` a la fois.
func cheer(count: int) -> void:
	if _extras.is_empty():
		return
	var seats := _extras.keys()
	for i in mini(count, seats.size()):
		var index: int = seats[randi() % seats.size()]
		if not is_seated(index) and not _jumps.has(index) and not _knocks.has(index):
			_jumps[index] = -randf() * 0.25  # departs un peu decales : pas un seul bloc
	set_process(true)


## Couleur du corps et de la tete, et emoji (index dans Emojis.FACES) du siege `index`.
func _dress(index: int, color: Color, emoji_index: int) -> void:
	# Les couleurs d'instance arrivent telles quelles au shader : en lineaire, comme source_color.
	_body.set_instance_color(index, color.srgb_to_linear())
	_head.set_instance_color(index, color.srgb_to_linear())
	_head.set_instance_custom_data(index, Color(emoji_index, 0.0, 0.0))


func clear_name(index: int) -> void:
	if _labels.has(index):
		(_labels[index] as Node).queue_free()
		_labels.erase(index)


## Image de la chaine devant le pseudo (null : pas d'image), a la hauteur du texte.
func set_icon(index: int, icon: Texture2D) -> void:
	var label: Label3D = _labels.get(index)
	if label == null:
		return
	var sprite := label.get_node_or_null(^"Icon") as Sprite3D
	if icon == null:
		if sprite != null:
			sprite.queue_free()
		return
	if sprite == null:
		sprite = Sprite3D.new()
		sprite.name = "Icon"
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.visibility_range_begin = label.visibility_range_begin
		sprite.visibility_range_begin_margin = label.visibility_range_begin_margin
		sprite.visibility_range_fade_mode = label.visibility_range_fade_mode
		label.add_child(sprite)
	sprite.texture = icon
	# Aussi haut qu'une ligne de texte, colle a gauche du pseudo (decalage en pixels de l'image).
	var height := _font.get_height(NAME_FONT_SIZE) * NAME_PIXEL_SIZE * 0.8
	sprite.pixel_size = height / icon.get_height()
	var text_width := _font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE).x * NAME_PIXEL_SIZE
	var icon_width := icon.get_width() * sprite.pixel_size
	sprite.offset = Vector2(-(text_width / 2.0 + ICON_GAP + icon_width / 2.0) / sprite.pixel_size, 0.0)


## Le spectateur du siege `index` a ecrit : il saute, et (`shout`) son message sort de lui.
## Les emotes (mot -> url, voir Twitch) sont retirees du texte ; la premiere s'affiche en image.
func say(index: int, message: String, emotes: Dictionary, shout: bool = true) -> void:
	if not is_seated(index):
		return
	_jumps[index] = 0.0
	set_process(true)
	if not shout:
		return
	var words: PackedStringArray = []
	var emote: Texture2D = null
	for word in message.split(" ", false):
		var image: Texture2D = Twitch.texture(emotes[word]) if emotes.has(word) else null
		if image == null:
			words.append(word)
		elif emote == null:
			emote = image
	_bubble(index, " ".join(words).left(BUBBLE_MAX_CHARS), emote)


## Siege dont le spectateur (figurant ou Twitch) est sur le segment from -> to (tete ou
## torse), -1 sinon. Les renverses ne comptent plus.
func hit_by(from: Vector3, to: Vector3) -> int:
	var torso_y := _head_place.origin.y * 0.62
	for index in _seats.size():
		if _knocks.has(index) or not (is_seated(index) or _extras.has(index)):
			continue
		var seat := _seats[index]
		var head_hit := Geometry3D.segment_intersects_sphere(from, to, seat * _head_place.origin, _head_radius + 0.04)
		var torso_hit := Geometry3D.segment_intersects_sphere(from, to, seat * Vector3(0.0, torso_y, 0.0), 0.22)
		if not head_hit.is_empty() or not torso_hit.is_empty():
			return index
	return -1


## Renverse le spectateur du siege `index`, pousse dans le sens de `push` (global).
func knock(index: int, push: Vector3) -> void:
	if index < 0 or index >= _seats.size() or _knocks.has(index):
		return
	_jumps.erase(index)
	var local := _seats[index].basis.inverse() * push
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3.BACK
	_knocks[index] = [0.0, Vector3.UP.cross(local.normalized()).normalized()]
	set_process(true)


func _process(delta: float) -> void:
	_turn_heads(delta)
	for index: int in _knocks.keys():
		var t: float = _knocks[index][0] + delta
		var angle := 0.0
		if t < KNOCK_FALL:
			angle = KNOCK_ANGLE * ease(t / KNOCK_FALL, 0.4)
		elif t < KNOCK_FALL + KNOCK_HOLD:
			angle = KNOCK_ANGLE
		elif t < KNOCK_FALL + KNOCK_HOLD + KNOCK_RISE:
			angle = KNOCK_ANGLE * (1.0 - smoothstep(0.0, 1.0, (t - KNOCK_FALL - KNOCK_HOLD) / KNOCK_RISE))
		else:
			_knocks.erase(index)
			_place(index, 0.0)
			continue
		_knocks[index][0] = t
		_place(index, 0.0, Basis(_knocks[index][1], angle))
	for index: int in _jumps.keys():
		var t: float = _jumps[index] + delta
		if t >= JUMP_TIME:
			_jumps.erase(index)
			_place(index, 0.0)
		else:
			_jumps[index] = t
			_place(index, JUMP_HEIGHT * sin(PI * maxf(t, 0.0) / JUMP_TIME))


## Un spectateur de temps en temps tourne la tete vers un voisin, ou la ramene devant lui.
func _turn_heads(delta: float) -> void:
	_look_timer -= delta
	if _look_timer <= 0.0 and not _seats.is_empty():
		_look_timer = LOOK_INTERVAL * randf_range(0.5, 1.5)
		var index := randi() % _seats.size()
		if (is_seated(index) or _extras.has(index)) and not _looks.has(index):
			var from: float = _head_yaw.get(index, 0.0)
			var to := 0.0 if absf(from) > 0.1 and randf() < 0.5 else randf_range(-LOOK_RANGE, LOOK_RANGE)
			_looks[index] = [from, to, 0.0]
	for index: int in _looks.keys():
		var look: Array = _looks[index]
		look[2] += delta
		var t := minf(look[2] / LOOK_TIME, 1.0)
		_head_yaw[index] = lerpf(look[0], look[1], smoothstep(0.0, 1.0, t))
		if t >= 1.0:
			_looks.erase(index)
		# Un spectateur qui saute ou renverse est repose par sa propre animation.
		if not _jumps.has(index) and not _knocks.has(index) and (is_seated(index) or _extras.has(index)):
			_place(index, 0.0)


## Pose le corps, la tete et le pseudo du siege `index`, souleves de `lift` metres, et
## bascules de `tilt` autour du siege (renverses).
func _place(index: int, lift: float, tilt: Basis = Basis.IDENTITY) -> void:
	var seat := (_seats[index] * Transform3D(tilt, Vector3.ZERO)).translated_local(Vector3(0.0, lift, 0.0))
	_body.set_instance_transform(index, seat * _body_place)
	var yaw: float = _head_yaw.get(index, 0.0)
	var turn := Basis(Vector3.UP, yaw)
	_head.set_instance_transform(index, seat * Transform3D(turn, _head_place.origin - turn * _head_place.origin) * _head_place)
	if _labels.has(index):
		(_labels[index] as Label3D).position = seat * Vector3(0.0, _head_top + NAME_GAP, 0.0)


func _bubble(index: int, text: String, emote: Texture2D) -> void:
	if _bubbles >= MAX_BUBBLES or (text.is_empty() and emote == null):
		return
	_bubbles += 1
	var start := _seats[index] * Vector3(0.0, _head_top + NAME_GAP + 0.12, 0.0)
	var root := Node3D.new()
	root.position = start
	root.scale = Vector3.ONE * 0.2
	add_child(root)
	var fading: Array[GeometryInstance3D] = []
	if emote != null:
		var sprite := Sprite3D.new()
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.texture = emote
		sprite.pixel_size = BUBBLE_EMOTE_HEIGHT / emote.get_height()
		sprite.position.y = BUBBLE_EMOTE_HEIGHT / 2.0
		root.add_child(sprite)
		fading.append(sprite)
	if not text.is_empty():
		var label := _label(text, BUBBLE_FONT_SIZE, Color(0.08, 0.08, 0.1))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.width = BUBBLE_WIDTH
		# Le texte monte au-dessus de l'emote, et s'allonge vers le haut s'il passe a la ligne.
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		label.position.y = BUBBLE_EMOTE_HEIGHT + 0.02 if emote != null else 0.0
		root.add_child(label)
		fading.append(label)
	var tween := create_tween().set_parallel()
	tween.tween_property(root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(root, "position:y", start.y + BUBBLE_RISE, BUBBLE_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for node in fading:
		tween.tween_property(node, "transparency", 1.0, BUBBLE_FADE).set_delay(BUBBLE_TIME - BUBBLE_FADE)
	tween.finished.connect(func() -> void:
		root.queue_free()
		_bubbles -= 1)


func _label(text: String, font_size: int, outline: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = _font
	label.font_size = font_size
	label.pixel_size = NAME_PIXEL_SIZE
	label.outline_size = NAME_OUTLINE
	label.outline_modulate = outline
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return label


func _multimesh(mesh: Mesh, material: Material, custom: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = custom
	multimesh.mesh = mesh
	multimesh.instance_count = _seats.size()
	for i in _seats.size():
		multimesh.set_instance_transform(i, HIDDEN)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = material
	add_child(instance)
	return multimesh


## Pose un vrai Avatar assis le temps que son clip s'applique, puis fige son bonhomme en
## maillage fixe et garde sa tete : la place de chacun par rapport au siege.
func _bake_template() -> void:
	var avatar := (load("res://scenes/world/avatar.tscn") as PackedScene).instantiate() as Avatar
	avatar.initial_pose = &"sit"
	avatar.visible = false
	add_child(avatar)
	for i in 3:
		await get_tree().process_frame
	var inverse := avatar.global_transform.affine_inverse()
	var body := avatar.get_node(^"Model/Avatar/Body/Stickman/GeneralSkeleton/SM_Simple_StickMan") as MeshInstance3D
	var head := avatar.get_node(^"Model/Avatar/Body/Head/EmojiHead") as MeshInstance3D
	# Sans rendu (bots --headless), le squelette n'existe pas cote RenderingServer : la peau
	# ne s'enregistre pas et le figeage echouait ("The source mesh must have its skin
	# registered..." dans les journaux des bots). Rien ne s'y dessine : le maillage au repos suffit.
	if DisplayServer.get_name() != "headless":
		_body_mesh = _simplified(body.bake_mesh_from_current_skeleton_pose())
	if _body_mesh == null:
		_body_mesh = body.mesh
	_body_place = inverse * body.global_transform
	_head_mesh = head.mesh.duplicate()
	if _head_mesh is SphereMesh:
		(_head_mesh as SphereMesh).radial_segments = 24
		(_head_mesh as SphereMesh).rings = 12
	_head_place = inverse * head.global_transform
	var radius := (head.mesh as SphereMesh).radius if head.mesh is SphereMesh else 0.25
	_head_radius = radius * _head_place.basis.get_scale().y
	_head_top = _head_place.origin.y + _head_radius
	avatar.queue_free()


## `mesh` avec deux fois moins de triangles (6 mm d'ecart) : un MultiMesh n'a pas de LOD par
## spectateur, la salle pleine dessinait des millions de triangles.
static func _simplified(mesh: Mesh) -> Mesh:
	if mesh == null:
		return null
	var arrays := mesh.surface_get_arrays(0)
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 25.0, [])
	if importer.get_surface_lod_count(0) == 0:
		return mesh
	arrays[Mesh.ARRAY_INDEX] = importer.get_surface_lod_indices(0, 0)
	var light := ArrayMesh.new()
	light.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return light


## Tous les emojis des tetes dans une image (ATLAS_COLUMNS colonnes), dans l'ordre de Emojis.FACES.
static func _emoji_atlas() -> Texture2D:
	var ids := Emojis.FACES.keys()
	var rows := ceili(ids.size() / float(ATLAS_COLUMNS))
	var atlas := Image.create_empty(ATLAS_CELL * ATLAS_COLUMNS, ATLAS_CELL * rows, false, Image.FORMAT_RGBA8)
	for i in ids.size():
		var image := Emojis.face_texture(ids[i]).get_image()
		if image == null:
			continue
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()  # importees avec mipmaps : seulement l'image pleine dans l'atlas
		image.convert(Image.FORMAT_RGBA8)
		image.resize(ATLAS_CELL, ATLAS_CELL, Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(image, Rect2i(0, 0, ATLAS_CELL, ATLAS_CELL), Vector2i(i % ATLAS_COLUMNS, i / ATLAS_COLUMNS) * ATLAS_CELL)
	atlas.generate_mipmaps()
	return ImageTexture.create_from_image(atlas)
