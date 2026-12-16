extends "res://tests/test_case.gd"
## Telephone du larpeur pendant les exposes : bip a jauge, buzzer d'un autre, echange de sujets
## (Game, cote hote) et ses applis (Phone, PhoneApps). Hors ligne : on pose l'etat de l'hote, on
## appelle les demandes comme si elles venaient du joueur local, puis on remet tout.

const STATE := ["phase", "_larper_id", "is_larper", "speaker_id", "speaker_subject", "subject", "talk_order", "_talk_order",
	"talk_index", "_assignments", "_images", "buzzed", "_srv_powers_used", "powers_used", "bleeping", "bleep_charge", "time_left",
	"accomplice_round", "asker", "_round_theme", "_srv_relay_counts"]

var _saved := {}
var _saved_players := {}
var _saved_transport := 0
var _me := 0


## Cinq joueurs, le larpeur est le joueur local (le 4e a passer), le 2e parle.
func _begin(larper_is_me: bool = true) -> Node:
	var game := autoload("Game")
	_saved.clear()
	for name in STATE:
		_saved[name] = game.get(name)
		if _saved[name] is Dictionary or _saved[name] is Array:
			_saved[name] = _saved[name].duplicate(true)
	_saved_players = autoload("Net").players
	_saved_transport = autoload("Net").transport
	autoload("Net").transport = autoload("Net").Transport.ENET  # hote : Net.is_host(), Net.local_id()
	_me = game.multiplayer.get_unique_id()
	var ids: Array[int] = [12, 13, 14, _me, 15]
	var players := {}
	game._assignments = {}
	game._images = {}
	for id in ids:
		players[id] = {"id": id, "name": "P%d" % id, "bot": true, "slot": ids.find(id), "color_index": ids.find(id)}
		game._assignments[id] = {"name": "s%d" % id, "wiki": "w%d" % id}
		game._images[id] = PackedByteArray([id % 256])
	autoload("Net").players = players
	game.phase = game.Phase.TALK
	game.accomplice_round = false
	game.asker = 0
	game._larper_id = _me if larper_is_me else 12
	game.is_larper = larper_is_me
	game.talk_order = ids.duplicate()
	game._talk_order = ids.duplicate()
	game.talk_index = 1
	game.speaker_id = 13
	game.speaker_subject = "s13"
	game.buzzed.clear()
	game._srv_powers_used = {}
	game.powers_used.clear()
	game.bleeping = false
	game.bleep_charge = 1.0
	game.time_left = 60.0
	return game


func _end() -> void:
	var game := autoload("Game")
	for name in STATE:
		game.set(name, _saved[name])
	autoload("Net").players = _saved_players
	autoload("Net").transport = _saved_transport


func test_swap_exchanges_subjects_but_not_what_was_prepared() -> void:
	var game := _begin()
	eq(game.swappable_ids(), [14, _me, 15] as Array[int], "ni l'orateur, ni qui a deja parle")
	game._req_swap_subjects(13, 14)
	game._req_swap_subjects(12, 14)
	game._req_swap_subjects(14, 14)
	eq(game._assignments[14]["name"], "s14", "orateur, deja passe ou le meme deux fois : refuse")
	ok(game.powers_used.is_empty(), "une demande refusee ne coute rien")
	game._req_swap_subjects(14, 15)
	eq([game._assignments[14]["name"], game._assignments[15]["name"]], ["s15", "s14"], "sujets echanges")
	eq([game._assignments[14]["wiki"], game._assignments[15]["wiki"]], ["w15", "w14"], "articles echanges")
	eq([game._images[14][0], game._images[15][0]], [15, 14], "images echangees")
	eq(game._private_state(14)["subject"], "s14", "revenu apres une coupure, il retrouve le sujet de ses notes")
	game._req_swap_subjects(14, 15)
	eq(game._assignments[14]["name"], "s15", "une seule fois par manche")
	eq(game.powers_used, [game.POWER_SWAP] as Array[StringName], "le larpeur le sait")
	_end()


func test_swapped_speaker_is_told_on_stage() -> void:
	var game := _begin(false)
	game.speaker_id = _me
	game.subject = "s14"
	game.speaker_subject = "s14"
	ok(not game.is_subject_swapped(), "sujet prepare : rien a dire")
	game.speaker_subject = "s15"
	ok(game.is_subject_swapped(), "sujet echange : l'orateur est prevenu")
	game.speaker_id = 13
	ok(not game.is_subject_swapped(), "seulement l'orateur")
	_end()


func test_buzz_with_someone_elses_buzzer() -> void:
	var game := _begin()
	game._req_buzz_for(13)
	game._req_buzz_for(_me)
	ok(game.buzzed.is_empty(), "ni l'orateur, ni soi")
	game._req_buzz_for(14)
	eq(game.buzzed, [14] as Array[int], "son buzzer est enfonce")
	game._req_buzz_for(15)
	eq(game.buzzed, [14] as Array[int], "une seule fois par manche")
	_end()


func test_only_the_larper_during_a_talk() -> void:
	var game := _begin(false)
	game._req_buzz_for(14)
	game._req_swap_subjects(14, 15)
	game._req_bleep(true)
	ok(game.buzzed.is_empty() and game._assignments[14]["name"] == "s14" and not game.bleeping, "un autre joueur : refuse")
	game._larper_id = _me
	game.phase = game.Phase.VOTE
	game._req_buzz_for(14)
	game._req_swap_subjects(14, 15)
	game._req_bleep(true)
	ok(game.buzzed.is_empty() and game._assignments[14]["name"] == "s14" and not game.bleeping, "hors d'un expose : refuse")
	_end()


func test_bleep_gauge() -> void:
	var game := _begin()
	game._req_bleep(true)
	ok(game.bleeping, "le bip commence")
	game._process(game.rules.bleep_time / 2.0)
	near(game.bleep_charge, 0.5, 0.01, "la jauge se vide")
	game._process(game.rules.bleep_time)
	ok(not game.bleeping, "vide : le bip s'arrete seul, meme bouton tenu")
	game._req_bleep(true)
	ok(not game.bleeping, "vide : pas de nouveau bip")
	game._process(game.rules.bleep_refill_time / 2.0)
	near(game.bleep_charge, 0.5, 0.01, "elle se remplit lentement")
	for i in 15:
		game._req_bleep(true)
		game._req_bleep(false)
		ok(not game.bleeping, "bouton relache, meme en tapotant tres vite")
	game._srv_relay_counts = {}
	game._req_bleep(true)
	game._rpc_phase(game.Phase.JUDGE, 5.0, {})
	ok(not game.bleeping, "l'expose finit : plus de bip")
	_end()


func test_phone_apps_only_for_the_larper() -> void:
	var game := _begin(false)
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	ok(phone._apps == null and phone._scroll.visible, "les autres n'ont que leurs notes")
	game._larper_id = _me
	game.is_larper = true
	phone.refresh()
	var apps := phone._apps
	if ok(apps != null and apps.visible, "applis du larpeur"):
		phone.set_raised(true, false)
		ok(phone.press_key(2), "touche 3 : Swap")
		ok(apps._pages[PhoneApps.App.SWAP].visible and not apps._pages[PhoneApps.App.BLEEP].visible and not phone._scroll.visible, "une appli a la fois")
		ok(apps._swap_button.disabled, "pas d'echange sans deux joueurs")
		for id: int in [14, _me, 15]:
			apps._pick(id)
		eq(apps._picked, [_me, 15] as Array[int], "deux joueurs au plus : le premier choisi s'en va")
		apps._swap_slots[0].pressed.emit()
		eq(apps._picked, [15] as Array[int], "un clic sur une case la vide")
		apps._pick(_me)
		apps._swap_button.pressed.emit()
		eq(game._assignments[15]["name"], "s%d" % _me, "l'echange part")
		ok(apps._swap_button.disabled and apps._picked.is_empty(), "puis l'appli se ferme pour la manche")
		ok(apps._used_marks[PhoneApps.App.SWAP].visible and not apps._used_marks[PhoneApps.App.BUZZ].visible, "cochee dans le dock")
		ok(phone.press_key(1), "touche 2 : Buzz")
		var target := apps._candidates(PhoneApps.App.BUZZ)[0]
		(apps._pickers[PhoneApps.App.BUZZ]["list"].get_child(0) as Button).pressed.emit()
		eq(game.buzzed, [target] as Array[int], "un seul clic buzze")
		Input.action_press(PhoneApps.BLEEP_KEY)
		phone.press_key(0)
		apps._process(0.0)
		ok(game.bleeping, "touche 1 : bip")
		Input.action_release(PhoneApps.BLEEP_KEY)
		apps._process(0.0)
		ok(not game.bleeping, "touche relachee : le bip s'arrete aussitot")
		apps._bleep_button.button_down.emit()
		apps._process(0.0)
		ok(not game.bleeping, "bouton deja relache : rien ne continue")
		ok(not phone.press_key(4), "touche 5 : pas pour le telephone")
		phone.show_notes()
		ok(phone._scroll.visible and not apps._page_holder.visible, "retour aux notes")
	var inside := phone.clamp_cursor(Vector2(-500, 99999))
	ok(phone.get_global_rect().has_point(inside), "la souris reste dans le telephone")
	game.is_larper = false
	phone.refresh()
	ok(not apps.visible and phone._scroll.visible, "manche suivante, plus larpeur : notes seulement")
	phone.free()
	_end()


## La souris arrive au milieu du telephone, sur le bouton du bip : le clic droit doit traverser
## les boutons jusqu'a StagePhase, qui range le telephone.
func test_right_click_goes_through_the_apps() -> void:
	var game := _begin()
	var root := (Engine.get_main_loop() as SceneTree).root
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	root.add_child(phone)
	phone.set_raised(true, false)
	for i in 4:
		await (Engine.get_main_loop() as SceneTree).process_frame
	var catcher := ClickCatcher.new()
	root.add_child(catcher)
	for control: Control in [phone._apps._bleep_button, phone._apps._dock_buttons[PhoneApps.App.SWAP]]:
		catcher.seen = 0
		for pressed: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_RIGHT
			click.pressed = pressed
			click.position = control.get_global_rect().get_center()
			click.global_position = click.position
			root.push_input(click, true)
		eq(catcher.seen, 2, "clic droit avale par %s" % control)
	ok(not game.bleeping, "le clic droit ne censure pas")
	catcher.free()
	phone.free()
	_end()


class ClickCatcher extends Node:
	var seen := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			seen += 1


## Huit joueurs aux noms longs, dans chaque langue : aucune page ne deborde du telephone.
func test_phone_apps_fit_in_every_language() -> void:
	var game := _begin()
	var players := {}
	var order: Array[int] = []
	for i in 8:
		var id := _me if i == 7 else 20 + i
		order.append(id)
		players[id] = {"id": id, "name": "Maximiliano WWWW", "bot": true, "slot": i, "color_index": i}
	autoload("Net").players = players
	game.talk_order = order
	game.speaker_id = order[0]
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	var locale := TranslationServer.get_locale()
	var column := phone.get_node("Body/Screen/VBox") as Control
	for code: String in ["en", "fr", "zh_CN", "ru", "es", "pt_BR", "de", "ja", "pl", "ko"]:
		TranslationServer.set_locale(code)
		phone.refresh()
		phone._apps._refresh_pickers()
		for app in [PhoneApps.App.BLEEP, PhoneApps.App.BUZZ, PhoneApps.App.SWAP]:
			phone._apps.open(app)
			for i in 4:
				await (Engine.get_main_loop() as SceneTree).process_frame
			var room := (phone.get_node("Body") as Control).size - Vector2(26, 26)
			var need := column.get_combined_minimum_size()
			ok(need.x <= room.x and need.y <= room.y, "%s, appli %d : il faut %s, il y a %s" % [code, app, need, room])
	TranslationServer.set_locale(locale)
	phone.free()
	_end()
