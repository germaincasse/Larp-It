extends Node
## Chat textuel entre joueurs (autoload TextChat), pour ceux qui n'ont pas de micro (retour du
## test du 2026-12-06).
##
## Envoi : send(texte) -> l'hote (_req_message) verifie l'auteur, la phase et le debit, nettoie
## le texte (caracteres invisibles, longueur), puis le renvoie a chaque joueur (_rpc_message).
## Les gros mots sont masques a l'affichage, chez celui qui lit (Game.clean_text, comme le chat
## Twitch), pas chez l'hote : chacun garde ses reglages Steam.
## Affichage : chaque message part dans la colonne de chat du direct (Game.post_chat, pendant les
## exposes) et dans message_received (ChatPanel du lobby et du vote).
## Saisie : ChatInput (scenes/chat/chat_input.tscn), ouvert par l'action chat_open.
## RPC ici et pas dans Game ou Net : ce chat ne touche ni au deroulement ni au registre.

## Un joueur a ecrit : `text` est deja passe par le filtre de gros mots du joueur local.
signal message_received(player_id: int, text: String)
## Un champ de saisie du chat s'ouvre ou se ferme (la colonne du direct reste visible pendant).
signal typing_changed(typing: bool)

## Action qui ouvre le champ de saisie (T, Entree, project.godot).
const OPEN_ACTION := &"chat_open"
## Colonne de chat des ecrans qui n'en ont pas (lobby, vote).
const OVERLAY_SCENE := "res://scenes/chat/chat_overlay.tscn"
## Longueur maximale d'un message, en caracteres (le champ et l'hote la font respecter).
const MAX_LENGTH := 120
## Debit autorise par joueur : BURST messages au plus sur BURST_WINDOW_MS, et pas plus de
## PER_SECOND par seconde (Game.is_flooding). Le meme calcul tourne chez l'emetteur pour lui
## refuser l'envoi tout de suite, plutot que de laisser son message se perdre chez l'hote.
const BURST := 5
const BURST_WINDOW_MS := 10_000
const PER_SECOND := 2
## Phases ou le chat s'affiche quelque part (lobby, exposes, debat, vote) : ailleurs l'hote refuse.
## Pas pendant la recherche : le larpeur pourrait se trahir, ou les autres se concerter.
const PHASES: Array[Game.Phase] = [Game.Phase.LOBBY, Game.Phase.TALK, Game.Phase.DEBATE, Game.Phase.VOTE]

## Caracteres invisibles ou qui retournent le texte (U+202E...), retours a la ligne : un message
## pourrait se faire passer pour un autre ou deborder de sa ligne (meme liste que Net.clean_name).
const _JUNK := "[\\p{Cc}\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2060}-\\x{2069}\\x{FEFF}]"

## Un champ de saisie du chat a le clavier (ChatInput.open / close).
var typing := false:
	set(value):
		if value != typing:
			typing = value
			typing_changed.emit(value)

static var _junk := RegEx.create_from_string(_JUNK)
## Heures (ms) des derniers messages : id -> PackedInt64Array. Chez l'hote pour tous les
## joueurs, chez un client pour lui seul (can_send).
var _sent_at: Dictionary = {}


func _ready() -> void:
	Net.session_ended.connect(func(_reason: String) -> void:
		_sent_at.clear()
		typing = false)
	# Colonne de chat du lobby et du vote, au-dessus des scenes. Chargee ici (load, pas preload) :
	# les bots (fenetre cachee) et les instances sans fenetre n'affichent rien.
	if not Args.has("bot") and DisplayServer.get_name() != "headless":
		add_child((load(OVERLAY_SCENE) as PackedScene).instantiate())


## Vrai si le chat est ouvert a cette phase.
func is_available() -> bool:
	return Net.is_active() and Game.phase in PHASES


## Nom de la touche principale d'une action, pour les rappels a l'ecran. toggle_mute et chat_open
## sont liees a un caractere (M comme Mute, T comme Type), pas a une position : en AZERTY la
## touche M reste M. Les autres actions, liees a une position, prennent la lettre du clavier du
## joueur (comme TalkHud.key_label, que l'autoload n'appelle pas : voir les class_name en headless).
func key_label(action: StringName) -> String:
	var pad := Gamepad.label(action)
	if pad != "":
		return pad
	for event in InputMap.action_get_events(action):
		var button := event as InputEventMouseButton
		if button != null:  # numerotes comme TalkHud.code_name
			return "M%d" % (button.button_index if button.button_index <= MOUSE_BUTTON_MIDDLE else button.button_index - 4)
		var key := event as InputEventKey
		if key == null:
			continue
		if key.physical_keycode != KEY_NONE:
			var label := key.physical_keycode
			if DisplayServer.get_name() != "headless":
				label = DisplayServer.keyboard_get_label_from_physical(key.physical_keycode)
			return OS.get_keycode_string(label if label != KEY_NONE else key.physical_keycode)
		if key.keycode != KEY_NONE:
			return OS.get_keycode_string(key.keycode)
	return ""


## Texte tel qu'il part : sans caracteres invisibles, sans espaces en trop, MAX_LENGTH au plus.
static func clean(raw: String) -> String:
	var text := _junk.sub(raw, " ", true).strip_edges()
	while "  " in text:
		text = text.replace("  ", " ")
	return text.left(MAX_LENGTH).strip_edges()


## Vrai si le joueur local peut envoyer un message maintenant (debit, phase).
func can_send() -> bool:
	return is_available() and not _over_burst(Net.local_id(), false)


## Envoie un message a tous les joueurs (par l'hote). Renvoie faux s'il est vide ou refuse
## (trop de messages d'affilee, chat ferme a cette phase) : le champ garde alors le texte.
func send(raw: String) -> bool:
	var text := clean(raw)
	if text.is_empty() or not can_send():
		return false
	_over_burst(Net.local_id(), true)
	_req_message.rpc_id(1, text)
	return true


## Vrai si `id` a deja envoye BURST messages ces BURST_WINDOW_MS. `record` : compte celui-ci.
func _over_burst(id: int, record: bool) -> bool:
	var now := Time.get_ticks_msec()
	var times: PackedInt64Array = _sent_at.get(id, PackedInt64Array())
	var kept := PackedInt64Array()
	for t in times:
		if now - t < BURST_WINDOW_MS:
			kept.append(t)
	var over := kept.size() >= BURST
	if record and not over:
		kept.append(now)
	_sent_at[id] = kept
	return over


func _show(player_id: int, raw: String) -> void:
	var text := clean(raw)
	if text.is_empty() or not Net.players.has(player_id):
		return
	var info: Dictionary = Net.players[player_id]
	var shown := Game.clean_text(text, Game.TextFilterScript.Context.CHAT, int(info.get("steam_id", 0)))
	Game.post_chat(Net.player_name(player_id), shown, Net.player_color(player_id))
	message_received.emit(player_id, shown)
	if player_id != Net.local_id():
		Sfx.play("notify", -16.0)


# --- Reseau ----------------------------------------------------------------------

## Fiable, canal 0 (par defaut) : un message ne doit ni se perdre ni arriver dans le desordre.
@rpc("any_peer", "call_local", "reliable")
func _req_message(raw: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if not Net.players.has(sender) or Game.phase not in PHASES:
		return
	# Texte enorme : refuse avant tout traitement (le champ en limite deja la longueur).
	if raw.length() > MAX_LENGTH * 4:
		return
	var text := clean(raw)
	if text.is_empty() or Game.is_flooding(sender, &"chat", PER_SECOND) or _over_burst(sender, true):
		return
	for id: int in Net.players:
		if id == multiplayer.get_unique_id():
			_show(sender, text)
		else:
			_rpc_message.rpc_id(id, sender, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_message(player_id: int, text: String) -> void:
	_show(player_id, text)
