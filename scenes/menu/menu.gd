extends Control
## Menu principal : le titre a gauche, une carte avec les facons de jouer a droite.
## Trouver une partie publique, heberger par Steam, rejoindre un ami, ou lancer une partie
## locale pour tester.

## Nombre de bots lances par le bouton "Essayer en solo".
@export_range(1, 7) var solo_bot_count: int = 3

@onready var _matchmaking: Button = %MatchmakingButton
@onready var _host_steam: Button = %HostSteamButton
@onready var _join_friend: Button = %JoinFriendButton
@onready var _host_local: Button = %HostLocalButton
@onready var _join_local: Button = %JoinLocalButton
@onready var _solo: Button = %SoloButton
@onready var _address_edit: LineEdit = %AddressEdit
@onready var _quit: Button = %QuitButton
@onready var _settings: Button = %SettingsButton
@onready var _settings_window: SettingsWindow = %SettingsWindow
@onready var _status: Label = %StatusLabel
@onready var _twitch_card: Control = %TwitchCard
@onready var _match_window: LobbyBrowser = %MatchWindow
@onready var _friends_window: OsWindow = %FriendsWindow
@onready var _friends_list: FriendList = %FriendsList
@onready var _friends_join: Button = %FriendsJoinButton
@onready var _friends_refresh: Button = %FriendsRefreshButton
@onready var _island_initial: Label = %IslandInitial
@onready var _island_picture: TextureRect = %IslandPicture
@onready var _island_dot: ColorRect = %IslandDot
@onready var _island_name: Label = %IslandName
@onready var _island_status: Label = %IslandStatus
@onready var _island_level: Label = %IslandLevel
@onready var _island_xp: ProgressBar = %IslandXp
@onready var _hats_window: HatsWindow = %HatsWindow
@onready var _help: Button = %HelpButton
@onready var _tutorial_window: OsWindow = %TutorialWindow
@onready var _tutorial_text: RichTextLabel = %TutorialText
@onready var _tutorial_prev: Button = %TutorialPrev
@onready var _tutorial_next: Button = %TutorialNext
@onready var _tutorial_dots: HBoxContainer = %TutorialDots
@onready var _credits: Button = %CreditsButton
@onready var _credits_window: OsWindow = %CreditsWindow
@onready var _credits_text: RichTextLabel = %CreditsText

const _GREY := Color(0.55, 0.55, 0.62)
## Etat Steam (SteamService.get_persona_state) -> texte et couleur de la pastille.
const _PERSONA_STATES := {
	1: ["Online", Color(0.3, 0.85, 0.45)],
	2: ["Busy", Color(0.95, 0.3, 0.35)],
	3: ["Away", Color(1, 0.72, 0.2)],
	4: ["Away", Color(1, 0.72, 0.2)],
	5: ["Online", Color(0.3, 0.85, 0.45)],
	6: ["Online", Color(0.3, 0.85, 0.45)],
	7: ["Invisible", _GREY],
}


func _ready() -> void:
	SteamService.avatar_loaded.connect(_on_avatar_loaded)
	SteamService.request_avatar(SteamService.steam_id)
	_refresh_island()
	_matchmaking.pressed.connect(_on_matchmaking)
	# Carte "Twitch" : cachee une fois le mode Twitch allume (il se coupe dans les parametres).
	_twitch_card.visible = not Profile.twitch_mode
	%TwitchButton.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_settings_window.enable_twitch_mode()
		_twitch_card.hide())
	_settings_window.closed.connect(func() -> void: _twitch_card.visible = not Profile.twitch_mode)
	_host_steam.pressed.connect(_on_host_steam)
	_join_friend.pressed.connect(_open_friends)
	_host_local.pressed.connect(_on_host_local)
	_join_local.pressed.connect(_on_join_local)
	_solo.pressed.connect(_on_solo)
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_local())
	# Partie locale et bots : visibles en debug ; en release, Ctrl+P (raccourci cache) les montre.
	_show_local_play(OS.is_debug_build())
	_quit.pressed.connect(get_tree().quit)
	_settings.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_settings_window.open())
	_settings_window.language_changed.connect(_on_language_changed)
	_friends_join.pressed.connect(_on_friends_join)
	_friends_refresh.pressed.connect(_fill_friends)
	_help.pressed.connect(_open_tutorial)
	_tutorial_prev.pressed.connect(_turn_tutorial_page.bind(-1))
	_tutorial_next.pressed.connect(_turn_tutorial_page.bind(1))
	# Parametres et "How to play" s'ouvrent au meme endroit : un seul a la fois. Superposes,
	# un clic dans celui du dessus remontait aussi celui du dessous (OsWindow._input releve
	# toute fenetre sous le clic) et les parametres disparaissaient derriere le tutoriel.
	_settings_window.opened.connect(_tutorial_window.close)
	_tutorial_window.opened.connect(_settings_window.close)
	_credits.pressed.connect(_open_credits)
	%IslandButton.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_hats_window.open())
	Profile.changed.connect(_refresh_island)
	var dev_button: Button = %DevScenesButton
	dev_button.visible = OS.is_debug_build()
	dev_button.pressed.connect(DevScenes.toggle)
	_matchmaking.disabled = not SteamService.has_lists()
	_host_steam.disabled = not SteamService.available
	_join_friend.disabled = not SteamService.has_lists()
	_set_status("")
	# Jeu lance depuis une invitation Steam : on rejoint tout de suite.
	if SteamService.pending_join_lobby != 0:
		var lobby_id := SteamService.pending_join_lobby
		SteamService.pending_join_lobby = 0
		_set_status(tr("Connecting..."))
		Net.join_steam(lobby_id)


func _process(_delta: float) -> void:
	if Net.connecting:
		_status.text = tr("Connecting...")


func _set_status(text: String) -> void:
	_status.text = text


## Ctrl+P (cache, aussi en release) : montre ou cache la partie locale et les bots, pour
## tester une version Steam sans deuxieme compte.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_P and key.is_command_or_control_pressed():
		_show_local_play(not _solo.visible)
		Sfx.play("ui_click")
		get_viewport().set_input_as_handled()


func _show_local_play(shown: bool) -> void:
	for node: Control in [_solo, _host_local, _join_local.get_parent() as Control]:
		node.visible = shown


## Ilot du bas : le compte Steam connecte, ou le pseudo local sans Steam.
func _refresh_island() -> void:
	var shown := SteamService.persona_name if SteamService.available else Profile.player_name
	if shown.strip_edges().is_empty():
		shown = tr("Player")
	_island_name.text = shown
	_island_initial.text = shown.strip_edges().left(1).to_upper()
	if SteamService.available:
		var state: Array = _PERSONA_STATES.get(SteamService.get_persona_state(), ["Offline", _GREY])
		_island_status.text = "%s · Steam" % tr(state[0])
		_island_dot.color = state[1]
	else:
		_island_status.text = tr("Steam unavailable")
		_island_dot.color = _GREY
	# Niveau et progression vers le suivant (barre pleine au niveau maximum).
	var level := Profile.level()
	var base: int = Cosmetics.LEVEL_XP[level - 1]
	var next := Cosmetics.next_level_xp(level)
	_island_level.text = tr("Level %d") % level
	_island_xp.max_value = maxi(next - base, 1) if next >= 0 else 1
	_island_xp.value = Profile.xp - base if next >= 0 else 1


func _on_avatar_loaded(user_id: int, texture: Texture2D) -> void:
	if user_id == SteamService.steam_id:
		_island_picture.texture = texture
		_island_picture.show()


## La langue vient de changer (fenetre des parametres) : les textes ecrits par code sont refaits.
func _on_language_changed() -> void:
	_set_status("")
	_refresh_island()


## "Trouver une partie" : la liste des salons publics (LobbyBrowser), avec la partie rapide.
## Rejoindre ou chercher passe par Net : _process affiche "Connecting..." pendant ce temps.
func _on_matchmaking() -> void:
	Sfx.play("ui_click")
	_match_window.open()


func _on_host_steam() -> void:
	Sfx.play("ui_click")
	_set_status(tr("Creating lobby..."))
	Net.host_steam()


func _on_host_local() -> void:
	Sfx.play("ui_click")
	var err := Net.host_enet()
	if err != OK:
		_set_status(tr("Port %d already in use") % Net.DEFAULT_PORT)


func _on_solo() -> void:
	Sfx.play("ui_click")
	if Net.host_enet() != OK:
		_set_status(tr("Port %d already in use") % Net.DEFAULT_PORT)
		return
	BotLauncher.spawn(solo_bot_count)


func _on_join_local() -> void:
	Sfx.play("ui_click")
	var address := _address_edit.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	_set_status(tr("Connecting to %s...") % address)
	if Net.join_enet(address) != OK:
		_set_status(tr("Invalid address."))


func _open_friends() -> void:
	Sfx.play("ui_click")
	_fill_friends()
	_friends_window.open()


func _fill_friends() -> void:
	_friends_list.fill(SteamService.get_friends_in_game(), "lobby", "No friends in game")


func _on_friends_join() -> void:
	var selected := _friends_list.get_selected_items()
	if selected.is_empty():
		return
	var lobby_id: Variant = _friends_list.get_item_metadata(selected[0])
	if lobby_id is int and int(lobby_id) != 0:
		_friends_window.close()
		_set_status(tr("Connecting..."))
		Net.join_steam(int(lobby_id))


## Regles du jeu, avec les durees et le bareme de game_rules.tres.
const TUTORIAL := """[center][img width=520]res://assets/ui/logo.svg[/img][/center]
[img width=44 height=44]res://assets/icons/apps/brief.svg[/img]  [b]The game[/b]
[center][img width=860]res://assets/images/tutorial/intro.jpg[/img][/center]
Larp It is an [b]improv social deduction game[/b]. Everyone gets a subject, researches it, then improvises a short talk about it on stage. But one player is the [b]larper[/b]: they get no subject, and spend the research time sabotaging everyone else. Nobody knows who the larper is, so watch, listen and talk it out (voice chat is always on) to unmask them at the vote.

[img width=44 height=44 color=#e8e6f5]res://assets/icons/lucide/pencil.svg[/img]  [b]1. Write (%d s)[/b]
[center][img width=860]res://assets/images/tutorial/write.jpg[/img][/center]
Each round starts with everyone writing a subject. It goes to another player at random, so make it fun to talk about. In Expert Mode (game settings), subjects come from the theme list instead.

[img width=44 height=44]res://assets/icons/apps/browser.svg[/img]  [b]2. Research (%d s)[/b]
[center][img width=860]res://assets/images/tutorial/research.jpg[/img][/center]
Use the browser on your PC to learn about your subject. Wikipedia is blocked, so dig with Glouglou. Write what you find in the notepad: you can reread it on your phone during your talk.

[img width=44 height=44]res://assets/icons/apps/hack.svg[/img]  [b]3. The larper[/b]
[center][img width=860]res://assets/images/tutorial/larper.jpg[/img][/center]
The larper watches everyone's screens and fires hacks at them: pop-ups, captchas, gravity... Hang in there. At a random moment the larper gets their PC back for %d seconds (counted once they sit down), learns their subject and gets Wikipedia, then goes back to hacking. On stage, they have to wing it.

[img width=44 height=44 color=#e8e6f5]res://assets/icons/lucide/dices.svg[/img]  [b]4. The wheel[/b]
[center][img width=860]res://assets/images/tutorial/wheel.jpg[/img][/center]
Before the talks, a wheel picks the round's twist out of 50: alien voices, a deaf speaker, hidden notes, earthquakes, a food fight... Some are improv challenges that land mid-talk: a sponsor to plug, a forbidden word, a plot twist, a question from the audience, an accent, explaining it to 5-year-olds. After the talk, the audience votes on whether the speaker pulled it off: %d points, won or lost. On Larper's Choice, the larper secretly picks the twist.

[img width=44 height=44 color=#e8e6f5]res://assets/icons/lucide/presentation.svg[/img]  [b]5. Talks (%d s each)[/b]
[center][img width=860]res://assets/images/tutorial/talk.jpg[/img][/center]
One by one, everyone takes the stage to present their subject. The speaker can draw on the big screen with markers (keys 1 to 8) and check their notes on their phone (F). The audience stands at their podiums and heckles: hold Q to pick a tomato, a rose, a paper ball or a banana, then right click to throw it. Had enough? Left click at your podium to buzz. When the whole audience has buzzed, the talk is over. The speaker earns %d per second for each listener who hasn't buzzed yet.

[img width=44 height=44 color=#e8e6f5]res://assets/icons/lucide/venetian-mask.svg[/img]  [b]6. Vote[/b]
[center][img width=860]res://assets/images/tutorial/vote.jpg[/img][/center]
Rank the best talks (not your own) and point out who you think the larper was. The player you accuse also counts as your 3rd place. Streaming? Turn on Twitch mode in the settings: your chat fills the empty seats and gets its own larper vote.

[img width=44 height=44 color=#e8e6f5]res://assets/icons/lucide/trophy.svg[/img]  [b]Points[/b]
[center][img width=860]res://assets/images/tutorial/scores.jpg[/img][/center]
• Your talk ranked 1st / 2nd / 3rd by a voter: %d / %d / %d
• Catching the larper: %d
• Larper: %d for each player fooled, +%d if fewer than half caught them
• Bonus stars at the end of the game: 3 random awards for what you did (most 1st places, most hacks, most headshots...), +%d each, ties all win
Hold Tab to see the live leaderboard.

%d rounds, %d to %d players. Highest score wins. Your score turns into XP: level up to unlock hats (click your profile in the main menu)."""


func _open_tutorial() -> void:
	Sfx.play("ui_click")
	var r := Game.rules
	var text: String = tr(TUTORIAL) % [r.write_time, r.research_time, r.larper_window,
		r.challenge_vote_points, r.talk_time, r.buzz_points_per_second,
		r.rank_points[0], r.rank_points[1], r.rank_points[2],
		r.found_larper_points, r.larper_fooled_points, r.larper_survive_bonus, BonusStars.POINTS,
		r.rounds, r.min_players, Net.MAX_PLAYERS]
	_tutorial_pages = tutorial_pages(text)
	assert(_tutorial_pages.size() == 8, "Tutoriel : une traduction a perdu une ligne vide entre deux etapes")
	_tutorial_window.open()  # avant la page : sa mise en page passe avant _fit_tutorial_page
	_show_tutorial_page(0)


var _tutorial_pages: PackedStringArray
var _tutorial_page := 0


## Une page par etape (sections separees par une ligne vide, dans toutes les langues) ; la
## derniere ligne (manches, joueurs, XP) rejoint la page des points. Titres agrandis.
static func tutorial_pages(text: String) -> PackedStringArray:
	text = text.replace("[img width=520]res://assets/ui/logo.svg", "[img width=340]res://assets/ui/logo.svg")
	var header := RegEx.create_from_string("(?m)^\\[img width=44 height=44(.*)$")
	text = header.sub(text, "[font_size=34][img width=56 height=56$1[/font_size]", true)
	var pages := text.split("\n\n", false)
	if pages.size() > 1:
		pages[pages.size() - 2] += "\n\n[i]%s[/i]" % pages[pages.size() - 1]
		pages.remove_at(pages.size() - 1)
	return pages


func _turn_tutorial_page(step: int) -> void:
	Sfx.play("ui_click")
	if _tutorial_page + step >= _tutorial_pages.size():
		_tutorial_window.close()
	else:
		_show_tutorial_page(_tutorial_page + step)


func _show_tutorial_page(page: int) -> void:
	_tutorial_page = clampi(page, 0, _tutorial_pages.size() - 1)
	_tutorial_text.text = _tutorial_pages[_tutorial_page]
	_fit_tutorial_page.call_deferred()
	_tutorial_prev.disabled = _tutorial_page == 0
	var last := _tutorial_page == _tutorial_pages.size() - 1
	_tutorial_next.text = tr("Got it!") if last else tr("Next")
	# Barre d'etapes : passees et courante en clair, a venir en transparence.
	for child in _tutorial_dots.get_children():
		child.free()  # tout de suite : queue_free laisserait l'ancienne barre une image de plus
	for i in _tutorial_pages.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(44 if i == _tutorial_page else 28, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Color(1, 1, 1, 1.0 if i == _tutorial_page else 0.55 if i < _tutorial_page else 0.2)
		_tutorial_dots.add_child(dot)


## L'image de la page retrecit jusqu'a ce que tout tienne sans defiler (certaines langues sont longues).
func _fit_tutorial_page() -> void:
	var text := _tutorial_pages[_tutorial_page]
	for width in range(860, 360, -40):
		_tutorial_text.text = text.replace("[img width=860]", "[img width=%d]" % width)
		if _tutorial_text.get_content_height() <= _tutorial_text.size.y:
			break
	_tutorial_text.scroll_to_line(0)


## Credits des assets tiers (sources : les CREDITS.md / LICENSE.txt de assets/ et addons/).
const CREDITS := """[center][img width=420]res://assets/ui/logo.svg[/img][/center]

[b]Music[/b]
"Backed Vibes", "Bass Vibes", "Hard Boiled", "Ultralounge", "Spy Glass", "On the Ground", "George Street Shuffle", "Mining by Moonlight"
Kevin MacLeod (incompetech.com)
Licensed under Creative Commons: By Attribution 4.0 License
https://creativecommons.org/licenses/by/4.0/

[b]Sound effects[/b] (CC0 / public domain)
Kenney (kenney.nl) · Juhani Junkala (SubspaceAudio) · Drozerix
Freesound: Bratok999, Eneasz, FunWithSound, I.fekry, Lumineve, RadioCounseling, Sadiquecat, WasabiWielder, deleted_user_6479820, dr_skitz, jimhancock, nebulasnails, nervousneal, plasterbrain, snakebarney, starnezio, xkeril
Wikimedia Commons: Anonimski, United States Air Force Band, ezwa and natalie (pdsounds.org)

[b]Emojis[/b]
All emojis designed by OpenMoji (openmoji.org), the open-source emoji and icon project.
Emily Jäger, Mariella Steeb, Antonia Wagner
License: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)

[b]Images[/b] (Wikimedia Commons, CC0 / public domain)
Daiima, Benoît Prieur, Romainbehar, Tangopaso, Pearson Scott Foresman, Snowmanradio, The Metropolitan Museum of Art, Marko Blažević, Mikhail Vasilyev, Stefan Ivanov, Cristian Grecu, Brian Holdsworth, Francisco de Goya

[b]Icons[/b]
Lucide (lucide.dev), ISC License, Copyright (c) 2026 Lucide Icons and Contributors
Tango Desktop Project (tango.freedesktop.org), public domain

[b]Fonts[/b] (SIL Open Font License 1.1)
Archivo Black, Copyright 2017 The Archivo Black Project Authors
Inter, Copyright 2020 The Inter Project Authors
Noto Sans JP / KR / SC, Copyright 2014-2021 Adobe, with Reserved Font Name 'Source'
Patrick Hand, Copyright (c) 2010-2012 Patrick Wagesreiter
VT323, Copyright 2011 The VT323 Project Authors

[b]Web[/b]
The in-game browser shows live pages from the web; their content belongs to their authors.
Search by DuckDuckGo and Brave Search. Encyclopedias: Wikipedia and Vikidia (CC BY-SA). Images via Bing and Wikipedia.

[b]Profanity filter[/b]
Steam text filtering when available. Word lists: "List of Dirty, Naughty, Obscene, and Otherwise Bad Words" (github.com/LDNOOBW), (c) 2012-2020 Shutterstock, Inc.
Licensed under Creative Commons: By Attribution 4.0 License, some entries left out
https://creativecommons.org/licenses/by/4.0/

[b]Software[/b]
GodotSteam, MIT License, Copyright (c) 2015-Current GP Garcia, Chris Ridenour, and Contributors
Steamworks SDK (c) Valve Corporation. Steam and the Steam logo are trademarks of Valve Corporation.
Portions of this software are copyright (c) The FreeType Project (www.freetype.org). All rights reserved.
ENet, Copyright (c) 2002-2020 Lee Salzman
Mbed TLS, Copyright The Mbed TLS Contributors, Apache License 2.0

[b]Made with Godot Engine[/b] (godotengine.org)
"""


func _open_credits() -> void:
	Sfx.play("ui_click")
	_credits_text.text = CREDITS + Engine.get_license_text()
	_credits_window.open()
