class_name StreamOverlay
extends Control
## Habillage "direct" de la vue des spectateurs pendant un expose : pastille LIVE,
## nombre de spectateurs, chrono, "Now Speaking" en bas a gauche, colonne de chat, viseur, et en
## bas le rappel des touches (touche, icone, un mot) avec les objets a lancer (noeud Items, un
## emplacement par objet du catalogue Game.throwables, chacun avec son anneau de recharge).
##
## Le chat affiche tout ce qui passe par Game.chat_message, plus le chat Twitch de la chaine
## du joueur (autoload Twitch, avec ses emotes). Pour brancher une autre source, appeler
## Game.post_chat(auteur, texte, couleur) : rien a changer ici.

## Scene d'une ligne de chat (res://scenes/talk/chat_message.tscn).
@export var message_scene: PackedScene
## Nombre de messages gardes ; les plus anciens sont retires. La colonne coupe ceux qui
## depassent en haut : de quoi la remplir sur toute sa hauteur.
@export var max_messages: int = 40
## Secondes restantes a partir desquelles le chrono passe au rouge.
@export var panic_seconds: int = 10

var _live_tween: Tween

@onready var _live_dot: CanvasItem = %LiveDot
@onready var _viewers: Label = %ViewerCount
@onready var _timer: Label = %StreamTimer
@onready var _name: Label = %SpeakerName
@onready var _subject: Label = %SpeakerSubject
@onready var _messages: VBoxContainer = %Messages
@onready var _items: HBoxContainer = %Items
## Colonne de chat : du haut jusqu'au-dessus du bandeau de l'orateur ; masquable (Parametres).
@onready var _chat: Control = $Chat
## Champ du chat textuel (TextChat), en bas de la colonne : ouvert par chat_open.
@onready var _chat_input: ChatInput = %ChatInput
## Rappel de la touche pour ecrire, dans la barre des touches du public.
@onready var _chat_hint: Control = $Actions/Chat
## Micro coupe : la pastille du joueur local (en haut a droite, aussi chez l'orateur), et
## l'icone devant le nom de l'orateur quand c'est le sien qui est coupe.
@onready var _mic_off: Control = $MicOff
@onready var _speaker_muted: Control = %SpeakerMuted

## Touche du menu radial (Q en QWERTY, A en AZERTY), affichee devant l'objet choisi.
var _radial_key := ""


## Vrai pour l'orateur : il ne garde que la colonne de chat, par-dessus son propre affichage
## (son sujet est en bas a gauche, a la place du bandeau "Now Speaking").
func set_chat_only(on: bool) -> void:
	for child: Node in get_children():
		# La pastille du micro coupe gere sa visibilite elle-meme (MicOffBadge).
		if child != _chat and child != _mic_off and child is CanvasItem:
			(child as CanvasItem).visible = not on


## Debat du mode complice : personne sur scene ni rien a lancer. Apres set_chat_only, qui
## rend tout visible.
func hide_speaker_parts() -> void:
	($Speaker as CanvasItem).visible = false
	($Actions/Throw as CanvasItem).visible = false


func _ready() -> void:
	# Un emplacement par objet du catalogue ; ceux en trop restent caches.
	var slots := _items.get_children()
	for i in slots.size():
		var known: bool = Game.throwables != null and i < Game.throwables.items.size()
		(slots[i] as Control).visible = known
		if known:
			(slots[i].get_node("Icon") as TextureRect).texture = Game.throwables.items[i].icon
	set_item(0)
	_refresh_keys()
	# Touches reattribuees dans les parametres (menu Echap) : les rappels suivent.
	Profile.bindings_changed.connect(_refresh_keys)
	Game.chat_message.connect(add_message)
	Twitch.message_received.connect(func(author: String, text: String, color: Color, emotes: Dictionary,
			channel: String) -> void: add_message(Game.clean_text(author), Game.clean_text(text), color, emotes,
			Twitch.channel_icon(channel)))
	Game.phase_changed.connect(_on_phase_changed)
	Net.players_changed.connect(refresh)
	Profile.changed.connect(refresh)
	Voice.mute_changed.connect(refresh)
	_chat_input.closed.connect(_refresh_chat_visible)
	visibility_changed.connect(_update_live_blink)
	refresh()
	_update_live_blink()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var seconds := ceili(Game.time_left)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_timer.modulate = Color(1.0, 0.4, 0.38) if seconds <= panic_seconds else Color.WHITE


## Met a jour le bandeau de l'orateur et le nombre de spectateurs.
func refresh() -> void:
	# VPN ON (roue des evenements) : l'orateur est anonyme.
	var vpn := TalkEvents.active(TalkEvents.VPN)
	_name.text = "???" if vpn else Net.player_name(Game.speaker_id)
	_subject.text = Game.speaker_subject
	_name.add_theme_color_override("font_color", Color.GRAY if vpn else Net.player_color(Game.speaker_id))
	# Orateur au micro coupe : le public sait que ce n'est pas son son qui manque.
	_speaker_muted.visible = not vpn and Voice.is_muted(Game.speaker_id)
	set_viewers(maxi(Net.players.size() - 1, 0))
	_refresh_chat_visible()


## Nombre affiche a cote de l'oeil (joueurs dans le public, plus tard spectateurs Twitch).
func set_viewers(count: int) -> void:
	_viewers.text = str(count)


## Montre l'objet que le spectateur va lancer (0 = le premier), seul dans la barre.
func set_item(index: int) -> void:
	var slots := _items.get_children()
	for i in slots.size():
		# Seul l'objet choisi reste dans la barre ; on en change avec le menu radial.
		(slots[i] as Control).visible = i == index
		(slots[i].get_node("Key/Label") as Label).text = _radial_key


## Le clic droit lance-t-il l'objet choisi ? Non quand on porte le logo (il lance le logo) :
## la pastille Throw de la barre palit, pour ne pas afficher deux "Throw" actifs.
func set_throw_available(available: bool) -> void:
	($Actions/Throw as CanvasItem).modulate.a = 1.0 if available else 0.45


## Recharge du lancer local : affichee sur l'icone de l'objet choisi (CooldownRing). Tous
## les emplacements la recoivent, pour qu'elle suive un changement d'objet en pleine recharge.
func set_cooldown(ready_at: int, duration_ms: int) -> void:
	for slot in _items.get_children():
		(slot.get_node("Icon/Cooldown") as CooldownRing).start(ready_at, duration_ms)


func _refresh_keys() -> void:
	_radial_key = TalkHud.key_label(&"radial_menu")
	for slot in _items.get_children():
		(slot.get_node("Key/Label") as Label).text = _radial_key
	# Lancer : clic droit par defaut (action throw), ou la touche choisie dans les parametres.
	TalkHud.show_binding(&"throw", $Actions/Throw/HBox/Key, $Actions/Throw/HBox/Mouse)
	($Actions/Chat/HBox/Key/Label as Label).text = TextChat.key_label(TextChat.OPEN_ACTION)
	# Pas de pastille Move : marcher, sauter, Echap sont des commandes classiques (retour du
	# 2026-12-01). Le rappel du telephone est pose sur le telephone lui-meme (Phone, noeud Hint).


## Ajoute une ligne en bas du chat.
func add_message(author: String, text: String, color: Color = Color.WHITE, emotes: Dictionary = {},
		icon: Texture2D = null) -> void:
	if message_scene == null:
		return
	var line := message_scene.instantiate() as ChatMessage
	_messages.add_child(line)
	line.setup(author, text, color, emotes, icon)
	_refresh_chat_visible()
	while _messages.get_child_count() > max_messages:
		var oldest := _messages.get_child(0)
		_messages.remove_child(oldest)
		oldest.queue_free()


func clear_chat() -> void:
	for line in _messages.get_children():
		_messages.remove_child(line)
		line.queue_free()
	_refresh_chat_visible()


## Colonne de chat : masquee dans les Parametres, ou vide sans aucun joueur en mode Twitch
## (retour du test du 2026-12-06 : une colonne vide a gauche ne sert a rien).
func _refresh_chat_visible() -> void:
	var twitch := Net.players.keys().any(func(id: int) -> bool: return not Net.player_twitch(id).is_empty())
	_chat.visible = Profile.show_chat and (twitch or _messages.get_child_count() > 0 or _chat_input.is_open())
	_chat_hint.visible = Profile.show_chat and not _chat_input.is_open()


## Chat textuel (TextChat) : T ou Entree ouvre le champ en bas de la colonne. Entree reste
## a l'orateur pour finir son expose (talk_end) : chez lui, seul T ouvre le chat. Le noeud est
## sous la scene de conference : il voit la touche avant elle (_unhandled_input).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not Profile.show_chat or _chat_input.is_open() or not TextChat.is_available():
		return
	if not event.is_action_pressed(TextChat.OPEN_ACTION) or event.is_echo():
		return
	if Game.is_local_speaker() and event.is_action(&"talk_end"):
		return
	get_viewport().set_input_as_handled()
	_chat_input.open()
	_refresh_chat_visible()


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase == Game.Phase.TALK_INTRO:
		clear_chat()
	refresh()


## La pastille LIVE clignote doucement tant que l'habillage est affiche.
func _update_live_blink() -> void:
	if _live_tween != null:
		_live_tween.kill()
		_live_tween = null
	_live_dot.modulate.a = 1.0
	if not is_visible_in_tree():
		return
	_live_tween = create_tween().set_loops()
	_live_tween.tween_property(_live_dot, "modulate:a", 0.25, 0.7)
	_live_tween.tween_property(_live_dot, "modulate:a", 1.0, 0.7)
