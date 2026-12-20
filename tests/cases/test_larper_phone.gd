extends "res://tests/test_case.gd"
## Telephone du larpeur pendant les exposes : echange de sujets (Game, cote hote), sujet decouvert au
## debut des exposes, et ses applis (Phone, PhoneApps), dont le PC sur le telephone tourne. Hors
## ligne : on pose l'etat de l'hote, on appelle les demandes comme si elles venaient du joueur
## local, puis on remet tout.

const STATE := ["phase", "_larper_id", "is_larper", "speaker_id", "speaker_subject", "subject", "subject_wiki", "talk_order",
	"_talk_order", "talk_index", "talk_count", "_assignments", "_images", "buzzed", "_srv_powers_used", "powers_used",
	"phone_battery", "time_left", "phase_duration", "speaker_image", "talk_slides", "talk_slide", "talk_build",
	"accomplice_round", "asker", "_round_theme", "_srv_relay_counts", "notes"]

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
	game.phone_battery = 1.0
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
	game._req_swap_subjects(14, 15)
	eq(game._assignments[14]["name"], "s14", "Swap retire (rules.subject_swap) : refuse")
	game.rules.subject_swap = true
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
	game.rules.subject_swap = false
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


func test_only_the_larper_during_a_talk() -> void:
	var game := _begin(false)
	game.rules.subject_swap = true
	game._req_swap_subjects(14, 15)
	eq(game._assignments[14]["name"], "s14", "un autre joueur : refuse")
	game._larper_id = _me
	game.phase = game.Phase.VOTE
	game._req_swap_subjects(14, 15)
	eq(game._assignments[14]["name"], "s14", "hors d'un expose : refuse")
	game.rules.subject_swap = false
	_end()


func test_larper_learns_subject_when_talks_begin() -> void:
	var game := _begin()
	game.phase = game.Phase.RESEARCH
	game.subject = ""
	game.subject_wiki = ""
	game._images.clear()  # l'annonce du premier expose n'a pas d'image a decoder
	eq(game._private_state(_me)["subject"], "", "recherche : pas de sujet, meme revenu apres une coupure")
	game._on_phase_timeout()
	eq(game.phase, game.Phase.TALK_INTRO, "premier expose annonce")
	eq([game.subject, game.subject_wiki], ["s%d" % _me, "w%d" % _me], "les exposes commencent : il decouvre son sujet")
	eq(game._private_state(_me)["subject"], "s%d" % _me, "et le retrouve s'il revient avant son expose")
	_end()


func test_pc_turns_the_phone_until_the_battery_is_empty() -> void:
	var game := _begin()
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	var turns: Array[bool] = []
	phone.sideways_changed.connect(func(on: bool) -> void: turns.append(on))
	phone.refresh()
	phone.set_raised(true, false)
	ok(phone.press_key(0), "touche 1 : PC (Swap retire)")
	if ok(phone.sideways and phone._desktop != null and phone._desktop.is_visible_in_tree(), "le telephone tourne : son PC"):
		ok(not phone._desktop._hacks_window.visible and phone._desktop.browser.wikipedia_unlocked, "sans console de hack, Wikipedia ouvert")
		ok(phone.screen_rect().has_point(phone.clamp_cursor(Vector2(-500, 99999))), "la souris reste dans le telephone tourne")
	var exits: Array[bool] = []
	phone.exit_requested.connect(func() -> void: exits.append(true))
	phone._close.pressed.emit()
	eq(exits.size(), 1, "bouton Close : StagePhase range le telephone")
	phone._process(game.rules.larper_phone_time / 2.0)
	near(game.phone_battery, 0.5, 0.01, "la batterie se vide")
	phone.set_raised(false, false)
	ok(not phone.sideways, "range : il n'est plus tourne")
	phone._process(game.rules.larper_phone_time)
	near(game.phone_battery, 0.5, 0.01, "range : la batterie ne bouge pas")
	phone.set_raised(true, false)
	ok(not phone.sideways, "ressorti : droit")
	phone.set_sideways(true)
	ok(phone.sideways and phone._desktop.visible, "la touche pour tourner : son PC")
	phone._process(game.rules.larper_phone_time)
	ok(not phone.sideways, "vide : le telephone se remet droit")
	phone._apps._process(0.0)
	phone.press_key(0)
	ok(not phone.sideways and phone._apps._dock_buttons[PhoneApps.App.PC].disabled, "plus de batterie : le PC ne s'ouvre plus")
	phone.set_sideways(true)
	ok(phone.sideways and not phone._desktop.visible and phone._land_scroll.is_visible_in_tree(), "la touche le tourne encore : ses notes en grand")
	phone.set_sideways(false)
	eq(turns, [true, false, true, false, true, false] as Array[bool], "les autres l'apprennent a chaque fois")
	game.phone_battery = 1.0
	ok(game.can_research_on_phone(), "avec de la batterie, avant son expose : le PC")
	game.talk_index = game.talk_order.find(_me)
	ok(not game.can_research_on_phone(), "son expose : plus de PC")
	phone.free()
	_end()


## Tout le monde peut tourner son telephone (bluff) : les autres y voient leurs notes en grand.
func test_anyone_turns_the_phone_to_bluff() -> void:
	var game := _begin(false)
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	game.notes = "Emus won"
	phone.set_sideways(true)
	ok(not phone.sideways, "range : il ne tourne pas")
	phone.set_raised(true, false)
	phone.set_sideways(true)
	if ok(phone.sideways and phone._desktop == null, "tourne, sans PC"):
		ok(phone._notes_page.is_visible_in_tree() and "Emus won" in phone._land_columns[0].text, "ses notes en grand")
		ok(not phone._close.visible and not phone._battery.visible, "ni bouton Close (pas de souris), ni batterie")
		phone._fill_columns("a\nb\nc\nd\ne")
		eq([phone._land_columns[0].text, phone._land_columns[1].text], ["a\nb\nc", "d\ne"], "deux colonnes, coupees a mi-hauteur")
		phone._fill_columns("x".repeat(200) + "\nb\nc\nd")
		eq(phone._land_columns[1].text, "b\nc\nd", "une longue ligne compte pour plusieurs rangees")
		phone._fill_columns("a\n\nb\nc\nd\ne")
		eq([phone._land_columns[0].text, phone._land_columns[1].text], ["a", "b\nc\nd\ne"], "plutot entre deux paragraphes")
	phone._process(5.0)
	eq(game.phone_battery, 1.0, "pas de batterie a vider")
	phone.set_raised(false, false)
	ok(not phone.sideways, "range : droit")
	phone.free()
	_end()


func test_phone_apps_only_for_the_larper() -> void:
	var game := _begin(false)
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	ok(phone._apps == null and phone._scroll.visible, "les autres n'ont que leurs notes")
	game._larper_id = _me
	game.is_larper = true
	game.rules.subject_swap = true  # Swap retire par defaut : on le remet pour le tester
	phone.refresh()
	var apps := phone._apps
	if ok(apps != null and apps.visible, "applis du larpeur"):
		phone.set_raised(true, false)
		ok(phone.press_key(0), "touche 1 : Swap")
		ok(apps._pages[PhoneApps.App.SWAP].visible and not phone._scroll.visible and not phone.sideways, "une appli a la fois")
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
		ok(apps._used_marks[PhoneApps.App.SWAP].visible, "cochee dans le dock")
		ok(not phone.press_key(3), "touche 4 : pas pour le telephone")
		phone.show_notes()
		ok(phone._scroll.visible and not apps._page_holder.visible, "retour aux notes")
	var inside := phone.clamp_cursor(Vector2(-500, 99999))
	ok(phone.get_global_rect().has_point(inside), "la souris reste dans le telephone")
	game.is_larper = false
	phone.refresh()
	ok(not apps.visible and phone._scroll.visible, "manche suivante, plus larpeur : notes seulement")
	phone.free()
	game.rules.subject_swap = false
	_end()


## Swap retire (playtest du 2026-12-18) : le dock n'a que PC et Notes, touches 1 et 2.
func test_swap_hidden_by_default() -> void:
	var game := _begin()
	var phone := (load("res://scenes/talk/phone.tscn") as PackedScene).instantiate() as Phone
	(Engine.get_main_loop() as SceneTree).root.add_child(phone)
	phone.refresh()
	var apps := phone._apps
	if ok(apps != null, "applis du larpeur"):
		ok(not apps._dock_buttons[PhoneApps.App.SWAP].get_parent().visible, "pas de Swap dans le dock")
		eq(apps.app, PhoneApps.App.NOTES, "le telephone s'ouvre sur les notes")
		phone.set_raised(true, false)
		ok(phone.press_key(1), "touche 2 : Notes")
		ok(not phone.sideways and apps.app == PhoneApps.App.NOTES, "les notes, sans tourner")
		ok(not phone.press_key(2), "touche 3 : rien")
	phone.free()
	_end()


## La souris arrive sur un bouton du telephone : le clic droit doit traverser les boutons jusqu'a
## StagePhase, qui range le telephone.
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
	for control: Control in [phone._apps._swap_button, phone._apps._dock_buttons[PhoneApps.App.SWAP]]:
		catcher.seen = 0
		for pressed: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_RIGHT
			click.pressed = pressed
			click.position = control.get_global_rect().get_center()
			click.global_position = click.position
			root.push_input(click, true)
		eq(catcher.seen, 2, "clic droit avale par %s" % control)
	ok(game.powers_used.is_empty(), "le clic droit n'echange rien")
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
		phone._apps._refresh_swap()
		for app in [PhoneApps.App.SWAP]:
			phone._apps.open(app)
			for i in 4:
				await (Engine.get_main_loop() as SceneTree).process_frame
			var room := (phone.get_node("Body") as Control).size - Vector2(26, 26)
			var need := column.get_combined_minimum_size()
			ok(need.x <= room.x and need.y <= room.y, "%s, appli %d : il faut %s, il y a %s" % [code, app, need, room])
	TranslationServer.set_locale(locale)
	phone.free()
	_end()


## Pendant la recherche, le larpeur a le meme PC que les autres : l'application Hacks en plus, le
## navigateur en moins (sauf pendant la fenetre ou l'hote le lui rend).
func test_larper_research_pc() -> void:
	var game := _begin()
	game.phase = game.Phase.RESEARCH
	var was_unlocked: bool = game.larper_unlocked
	game.larper_unlocked = false
	var desktop: Control = (load("res://scenes/desktop/desktop.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(desktop)
	desktop.start_session()
	desktop._process(0.0)
	ok(desktop._hacks_window.visible and desktop._icon_hacks.visible, "larpeur : application Hacks ouverte")
	ok(not desktop._browser_window.visible and not desktop._icon_browser.visible, "larpeur : pas de navigateur")
	ok(desktop._brief_window.visible and desktop._icon_notepad.visible and desktop._icon_brief.visible, "larpeur : le reste du PC")
	game.larper_unlocked = true
	desktop._on_brief_changed()
	desktop._process(0.0)
	ok(desktop._browser_window.visible and desktop._icon_browser.visible, "PC rendu : le navigateur revient")
	game.larper_unlocked = false
	desktop._on_brief_changed()
	desktop._process(0.0)
	ok(not desktop._icon_browser.visible and desktop._icon_hacks.visible, "fenetre finie : plus de navigateur")
	game.is_larper = false
	desktop.start_session()
	desktop._process(0.0)
	ok(not desktop._hacks_window.visible and not desktop._icon_hacks.visible, "expert : pas d'application Hacks")
	ok(desktop._browser_window.visible and desktop._icon_browser.visible, "expert : le navigateur")
	desktop.free()
	game.larper_unlocked = was_unlocked
	_end()


## Le bureau existe des le salon : Slides coche ensuite par l'hote doit y mettre Pointless, chez le
## larpeur comme chez les autres.
func test_slides_turned_on_in_the_lobby_reach_the_larper_pc() -> void:
	var game := _begin()
	var had_slides: bool = game.rules.slides
	game.rules.slides = false
	var desktop: Control = (load("res://scenes/desktop/desktop.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(desktop)
	desktop._process(0.0)
	ok(not desktop._icon_slides.visible, "Slides decoche : pas de Pointless")
	game.rules.slides = true
	game.config_changed.emit()
	game.phase = game.Phase.RESEARCH
	desktop.start_session()
	desktop._process(0.0)
	ok(desktop._icon_slides.visible, "larpeur : icone Pointless")
	desktop._icon_slides.pressed.emit()
	ok(desktop._slides_window.visible, "et elle ouvre Pointless")
	eq(desktop.help._list.item_count, desktop.help.TOPICS.size(), "l'aide explique Pointless")
	ok(desktop.browser._page_home._images_button.visible, "Glouglou cherche des images")
	desktop.free()
	game.rules.slides = had_slides
	_end()
