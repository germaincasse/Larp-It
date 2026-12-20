class_name CustomiseWindow
extends OsWindow
## Personnalisation du joueur en carrousels, ouverte par le bouton Customise du dock (menu
## principal). L'avatar en grand, des fleches de part et d'autre du chapeau et de la tete :
## les chapeaux voisins flottent de chaque cote (ceux pas encore gagnes en transparence, avec
## un cadenas et leur niveau), les tetes voisines aussi. Un chapeau gagne est porte des qu'on
## tombe dessus ; un chapeau verrouille se montre sur l'avatar, avec son cadenas, sans etre
## porte. La couleur reste une grille de pastilles, dans le coin en bas a droite. Niveau et
## XP en haut.
## Meme fenetre dans le salon (bouton Customise de LobbyUI) : chaque choix part aussi a l'hote
## (Net.request_look), qui refuse une couleur deja portee ; celles des autres sont barrees.
## Version precedente, en liste : HatsWindow (hats_window.tscn), gardee de cote.

## Ecart entre l'element choisi et ses voisins, position des fleches (metres dans la scene
## 3D, de chaque cote de la tete), hauteur du rang des chapeaux au-dessus du centre de la tete.
@export var slot_spacing: float = 0.6
@export var arrow_distance: float = 1.05
@export var hat_row_height: float = 0.26
## Hauteur du milieu d'un chapeau porte au-dessus du centre de la tete (m) : les chapeaux
## voisins sont remontes pour que leur milieu tombe sur le rang des chapeaux.
@export var hat_center_offset: float = 0.14
## Taille des chapeaux voisins par rapport a celui de la tete.
@export var neighbor_scale: float = 0.75
## Opacite des voisins : chapeaux gagnes, chapeaux verrouilles, tetes (0 a 1).
@export_range(0.0, 1.0) var owned_opacity: float = 1.0
@export_range(0.0, 1.0) var locked_opacity: float = 0.4
@export_range(0.0, 1.0) var face_opacity: float = 0.6
## Duree du glissement d'un cran (s).
@export var slide_time: float = 0.22
## Balancement de l'avatar (radians), tours par seconde des chapeaux voisins.
@export var sway: float = 0.25
@export var neighbor_spin: float = 0.12

@onready var _level: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _xp: Label = %XpLabel
@onready var _count: Label = %CountLabel
@onready var _stage: Control = %Stage
@onready var _camera: Camera3D = %Camera
@onready var _avatar: Avatar = %Avatar
@onready var _neighbors: Node3D = %Neighbors
@onready var _hat_name: Label = %HatName
@onready var _hat_lock: Control = %HatLock
@onready var _hat_lock_level: Label = %HatLockLevel
@onready var _hat_prev: Button = %HatPrev
@onready var _hat_next: Button = %HatNext
@onready var _face_prev: Button = %FacePrev
@onready var _face_next: Button = %FaceNext
## Voisins du chapeau (gauche, droite) : bouton par-dessus le chapeau 3D, cadenas, "aucun".
@onready var _hat_slots: Array[Button] = [%HatLeft, %HatRight]
@onready var _face_slots: Array[TextureButton] = [%FaceLeft, %FaceRight]
@onready var _colors: ColorGrid = %ColorGrid
@onready var _hats: Node3D = _avatar.get_node(^"Model/Avatar/Body/Head/Hats")
@onready var _head: Node3D = _avatar.get_node(^"Model/Avatar/Body/Head")

## Chapeaux dans l'ordre du carrousel ("" = aucun), puis les tetes.
var _hat_ids: Array[String] = [""]
var _face_ids: Array[String] = []
var _hat_index := 0
var _face_index := 0
## Decalage en crans pendant un glissement (1 ou -1 au depart, 0 a l'arrivee).
var _hat_slide := 0.0
var _face_slide := 0.0
var _hat_tween: Tween
var _face_tween: Tween
var _pop_tween: Tween
## Tete de l'avatar au repos, face a la camera (reperes des emplacements du carrousel).
var _head_rest := Transform3D.IDENTITY
## Copies des chapeaux voisins (gauche, droite), dans un pivot chacune ; null : aucun chapeau.
var _hat_copies: Array[Node3D] = [null, null]
var _time := 0.0
## Pose du noeud des chapeaux sur la tete (le "pop" d'un chapeau pose joue sur son echelle).
var _hats_rest := Transform3D.IDENTITY


func _ready() -> void:
	super()
	# Pastille d'appli Office : baguette blanche sur carre ambre, comme le bouton Customise du menu.
	icon = Office.square_icon(Office.AMBER, 30, preload("res://assets/icons/lucide/wand-sparkles.svg"))
	_hats_rest = _hats.transform
	for hat_id: String in Cosmetics.HATS:
		_hat_ids.append(hat_id)
	for face_id: String in Emojis.FACES:
		_face_ids.append(face_id)
	_avatar.name_shown = false
	_hat_prev.pressed.connect(_step_hat.bind(-1))
	_hat_next.pressed.connect(_step_hat.bind(1))
	_face_prev.pressed.connect(_step_face.bind(-1))
	_face_next.pressed.connect(_step_face.bind(1))
	_hat_slots[0].pressed.connect(_step_hat.bind(-1))
	_hat_slots[1].pressed.connect(_step_hat.bind(1))
	_face_slots[0].pressed.connect(_step_face.bind(-1))
	_face_slots[1].pressed.connect(_step_face.bind(1))
	# Hors partie, aucune couleur n'est prise. En salon, l'hote refuse celle d'un autre joueur : la
	# liste des joueurs qui revient remet alors la bonne (_on_players_changed).
	_colors.color_picked.connect(func(index: int) -> void:
		Profile.set_color_index(index)
		_avatar.player_color = Profile.look_color()
		_show_face()
		_colors.show_state(index, _taken_colors())
		_send_look(index))
	Net.players_changed.connect(_on_players_changed)
	opened.connect(refresh)
	set_process(false)


## Remplit la fenetre a partir du profil (a chaque ouverture).
func refresh() -> void:
	var level := Profile.level()
	var base: int = Cosmetics.LEVEL_XP[level - 1]
	var next := Cosmetics.next_level_xp(level)
	_level.text = tr("Level %d") % level
	_xp_bar.max_value = maxi(next - base, 1) if next >= 0 else 1
	_xp_bar.value = Profile.xp - base if next >= 0 else 1
	_xp.text = "%d / %d XP" % [Profile.xp, next] if next >= 0 else tr("Max level")
	var owned := 0
	for hat_id: String in Cosmetics.HATS:
		if Profile.owns_hat(hat_id):
			owned += 1
	_count.text = tr("%d / %d hats") % [owned, Cosmetics.HATS.size()]
	_avatar.player_color = _look_color()
	_colors.show_state(_color_index(), _taken_colors())  # -1 (pas encore choisie) : aucune cochee
	_avatar.rotation.y = PI
	_head_rest = _head.global_transform
	_hat_index = maxi(_hat_ids.find(Profile.hat), 0)
	_face_index = maxi(_face_ids.find(Emojis.valid(Profile.emoji)), 0)
	_hat_slide = 0.0
	_face_slide = 0.0
	_show_hat()
	_show_face()
	_time = 0.0
	set_process(true)


func close() -> void:
	super()
	set_process(false)


# -----------------------------------------------------------------------------
# Salon : la couleur portee vient de l'hote, les choix lui sont envoyes
# -----------------------------------------------------------------------------

func _in_session() -> bool:
	return Net.is_active() and Net.players.has(Net.local_id())


func _color_index() -> int:
	return Net.player_color_index(Net.local_id()) if _in_session() else Profile.color_index()


func _look_color() -> Color:
	return Net.player_color(Net.local_id()) if _in_session() else Profile.look_color()


## Couleurs portees par les autres joueurs du salon (aucune hors partie).
func _taken_colors() -> Array[int]:
	var taken: Array[int] = []
	if _in_session():
		for id: int in Net.players:
			if id != Net.local_id():
				taken.append(Net.player_color_index(id))
	return taken


## En salon, le choix part a l'hote (`color_index` -1 : couleur inchangee).
func _send_look(color_index := -1) -> void:
	if _in_session():
		Net.request_look(color_index, Profile.hat, Profile.emoji)


## Arrivees, departs, couleur refusee : pastilles et avatar a jour, fenetre ouverte.
func _on_players_changed() -> void:
	if not visible or not _in_session():
		return
	_colors.show_state(_color_index(), _taken_colors())
	if _avatar.player_color != _look_color():
		_avatar.player_color = _look_color()
		_show_face()


func _process(delta: float) -> void:
	_time += delta
	# L'avatar se balance un peu pour montrer le chapeau sous plusieurs angles.
	_avatar.rotation.y = PI + sin(_time * 0.8) * sway
	_place()


# -----------------------------------------------------------------------------
# Chapeaux
# -----------------------------------------------------------------------------

func _step_hat(direction: int) -> void:
	Sfx.play("ui_click")
	_hat_index = posmod(_hat_index + direction, _hat_ids.size())
	_show_hat()
	# Les voisins partent d'un cran plus loin et glissent a leur place ; le chapeau qui
	# quitte la tete sort du centre.
	_hat_slide = float(direction)
	if _hat_tween != null:
		_hat_tween.kill()
	_hat_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hat_tween.tween_property(self, "_hat_slide", 0.0, slide_time)
	_pop_hat()


## Chapeau choisi sur l'avatar (porte s'il est gagne), legende, voisins.
func _show_hat() -> void:
	var hat_id := _hat_ids[_hat_index]
	_avatar.set_hat(StringName(hat_id))
	var owned := Profile.owns_hat(hat_id)
	if owned and hat_id != Profile.hat:
		Profile.set_hat(hat_id)
		_send_look()
	_hat_name.text = tr(Cosmetics.hat_name(hat_id))
	# Couleur de rarete, sauf "commun" (gris : il aurait l'air desactive).
	if owned and not hat_id.is_empty() and Cosmetics.hat_rarity(hat_id) != Cosmetics.Rarity.COMMON:
		_hat_name.add_theme_color_override(&"font_color", Cosmetics.RARITY_COLORS[Cosmetics.hat_rarity(hat_id)])
	else:
		_hat_name.remove_theme_color_override(&"font_color")
	_hat_lock.visible = not owned
	if not owned:
		_hat_lock_level.text = tr("Level %d") % Cosmetics.hat_level(hat_id)
	for side in 2:
		var neighbor_id := _hat_ids[posmod(_hat_index + (side * 2 - 1), _hat_ids.size())]
		if _hat_copies[side] != null:
			_hat_copies[side].queue_free()
			_hat_copies[side] = null
		var slot := _hat_slots[side]
		(slot.get_node(^"Empty") as Control).visible = neighbor_id.is_empty()
		(slot.get_node(^"Lock") as Control).visible = not Profile.owns_hat(neighbor_id)
		(slot.get_node(^"Lock/HBox/Level") as Label).text = str(Cosmetics.hat_level(neighbor_id))
		slot.tooltip_text = tr(Cosmetics.hat_name(neighbor_id))
		if neighbor_id.is_empty():
			continue
		# Copie du chapeau dans un pivot qui joue la tete : meme pose qu'une fois porte.
		var pivot := Node3D.new()
		var copy := _hats.get_node(NodePath(neighbor_id)).duplicate() as Node3D
		copy.transform = _hats_rest * copy.transform
		copy.visible = true
		pivot.add_child(copy)
		pivot.set_meta(&"opacity", owned_opacity if Profile.owns_hat(neighbor_id) else locked_opacity)
		_neighbors.add_child(pivot)
		_hat_copies[side] = pivot
	_place()


## Le chapeau qui arrive sur la tete grossit d'un coup, comme pose.
func _pop_hat() -> void:
	if _pop_tween != null:
		_pop_tween.kill()
	_hats.scale = _hats_rest.basis.get_scale() * 0.6
	_pop_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_hats, "scale", _hats_rest.basis.get_scale(), slide_time * 1.4)


# -----------------------------------------------------------------------------
# Tetes
# -----------------------------------------------------------------------------

func _step_face(direction: int) -> void:
	Sfx.play("ui_click")
	_face_index = posmod(_face_index + direction, _face_ids.size())
	_show_face()
	_face_slide = float(direction)
	if _face_tween != null:
		_face_tween.kill()
	_face_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_face_tween.tween_property(self, "_face_slide", 0.0, slide_time)


func _show_face() -> void:
	var face_id := _face_ids[_face_index]
	if face_id != Profile.emoji:
		Profile.set_emoji(face_id)
		_send_look()
	_avatar.emoji = face_id
	for side in 2:
		var neighbor_id := _face_ids[posmod(_face_index + (side * 2 - 1), _face_ids.size())]
		# Le visage tel que sur la tete (boule a la couleur du joueur), sans nom (playtest 2026-12).
		_face_slots[side].texture_normal = Emojis.face_texture(neighbor_id)
		_face_slots[side].self_modulate = Color(_avatar.player_color, 1.0)
	_place()


# -----------------------------------------------------------------------------
# Placement : les reperes 3D (autour de la tete au repos) projetes sur la scene 2D
# -----------------------------------------------------------------------------

func _place() -> void:
	if not is_visible_in_tree():
		return
	var right := _camera.global_basis.x
	var up := Vector3.UP * hat_row_height
	var center := _head_rest.origin
	for side in 2:
		var lane := float(side * 2 - 1)
		# Chapeaux voisins : position en crans (glissement compris), opacite selon la distance.
		var at := lane + _hat_slide
		var spot := center + right * at * slot_spacing
		var lift := Vector3.UP * (hat_row_height - hat_center_offset * neighbor_scale)
		var copy := _hat_copies[side]
		if copy != null:
			copy.transform = Transform3D(Basis(Vector3.UP, _time * neighbor_spin * TAU) * _head_rest.basis * neighbor_scale, spot + lift)
			_set_opacity(copy, float(copy.get_meta(&"opacity")) * _fade(at))
		_center_on(_hat_slots[side], spot + up)
		_hat_slots[side].modulate.a = _fade(at)
		# Tetes voisines.
		var face_at := lane + _face_slide
		_center_on(_face_slots[side], center + right * face_at * slot_spacing)
		_face_slots[side].modulate.a = face_opacity * _fade(face_at)
	_center_on(_hat_prev, center - right * arrow_distance + up)
	_center_on(_hat_next, center + right * arrow_distance + up)
	_center_on(_face_prev, center - right * arrow_distance)
	_center_on(_face_next, center + right * arrow_distance)


## Visible a un cran du centre, efface au centre (sous l'element choisi) et a deux crans.
func _fade(at: float) -> float:
	var distance := absf(at)
	return clampf(2.0 - distance, 0.0, 1.0) * clampf(distance * 1.5, 0.0, 1.0)


func _center_on(control: Control, world: Vector3) -> void:
	control.position = (_camera.unproject_position(world) - control.size / 2.0).round()


## Opacite d'un chapeau 3D : transparence de chacun de ses maillages.
func _set_opacity(node: Node, opacity: float) -> void:
	var mesh := node as GeometryInstance3D
	if mesh != null:
		mesh.transparency = 1.0 - opacity
	for child in node.get_children():
		_set_opacity(child, opacity)
