class_name TutorialWindow
extends OsWindow
## "How to play" : les regles, une page par etape. Ouverte par le menu et par le menu pause (show_rules).

@onready var _tutorial_text: RichTextLabel = %TutorialText
@onready var _tutorial_prev: Button = %TutorialPrev
@onready var _tutorial_next: Button = %TutorialNext
@onready var _tutorial_dots: HBoxContainer = %TutorialDots


func _ready() -> void:
	super()
	_tutorial_prev.pressed.connect(_turn_tutorial_page.bind(-1))
	_tutorial_next.pressed.connect(_turn_tutorial_page.bind(1))


## Regles du jeu, avec les durees et le bareme de game_rules.tres.
const TUTORIAL := """[center][img width=520]res://assets/ui/logo.svg[/img][/center]
[img width=44 height=44]res://assets/icons/apps/brief.svg[/img]  [b]The game[/b]
[center][img width=860]res://assets/images/tutorial/intro.jpg[/img][/center]
Larp It is an [b]improv social deduction game[/b]. Everyone gets a subject, researches it, then improvises a short talk about it on stage. But one player is the [b]larper[/b]: they get no subject, and spend the research time sabotaging everyone else. Nobody knows who the larper is, so watch, listen and talk it out (voice chat is always on) to unmask them at the vote.
These are the Classic rules. In the lobby, the host can also pick Teams (pairs share one PC and one subject) or Larper + Accomplice (no PC, no talks: a debate in a circle).

[img width=44 height=44 color=#1b1e24]res://assets/icons/lucide/pencil.svg[/img]  [b]1. Write (%d s)[/b]
[center][img width=860]res://assets/images/tutorial/write.jpg[/img][/center]
Each round starts with everyone writing a subject. It goes to another player at random, so make it fun to talk about. In Expert Mode (game settings), subjects come from the theme list instead.

[img width=44 height=44 color=#1b1e24]res://assets/icons/lucide/dices.svg[/img]  [b]2. The wheel[/b]
[center][img width=860]res://assets/images/tutorial/wheel.jpg[/img][/center]
Once the subjects are handed out, a wheel picks the round's twist out of 48: alien voices, a deaf speaker, hidden notes, earthquakes, a food fight... Some are improv challenges that land mid-talk: a sponsor to plug, a forbidden word, a plot twist, a question from the audience, an accent, explaining it to 5-year-olds. After the talk, the audience votes on whether the speaker pulled it off: %d points, won or lost. On Larper's Choice, the larper secretly picks the twist.

[img width=44 height=44]res://assets/icons/apps/browser.svg[/img]  [b]3. Research (%d s)[/b]
[center][img width=860]res://assets/images/tutorial/research.jpg[/img][/center]
Use the browser on your PC to learn about your subject, on Glouglou or Wikipedia. Write what you find in the notepad: you can reread it on your phone during your talk. Done early? Click Ready on the taskbar: once everyone is ready, the talks begin.

[img width=44 height=44]res://assets/icons/apps/slides.svg[/img]  [b]Slides[/b]
[center][img width=860]res://assets/images/tutorial/slides.jpg[/img][/center]
Your PC also has Pointless: one slide to make for your talk during the research. Text, pictures from Glouglou, colors, and far too many effects. It goes up on the big screen during your talk: press X to show the next element. The larper makes one too, around a picture of a subject they don't know yet.

[img width=44 height=44]res://assets/icons/apps/hack.svg[/img]  [b]4. The larper[/b]
[center][img width=860]res://assets/images/tutorial/larper.jpg[/img][/center]
The larper watches everyone's screens and fires hacks at them from the Hacks app on their PC: pop-ups, captchas, gravity... Hacked a lot? You may lose your Wi-Fi: press the routers in the server room until one shows the code in your color, then type it on your PC. The larper only learns their subject when the talks begin. During the others' talks, they can turn their phone sideways (R) to look it up on their PC. Everyone can see it, but anyone can turn theirs to bluff.

[img width=44 height=44 color=#1b1e24]res://assets/icons/lucide/presentation.svg[/img]  [b]5. Talks (%d s each)[/b]
[center][img width=860]res://assets/images/tutorial/talk.jpg[/img][/center]
One by one, everyone takes the stage to present their subject. The speaker can draw on the big screen with markers (keys 1 to 8) and check their notes on their phone (F). The audience stands at their podiums and heckles: hold Q to pick a tomato, a rose, a paper ball or a banana peel, then right click to throw it. Got a question? Press E to raise your hand: the speaker's clock stops while you ask. Had enough? Left click at your podium to buzz. When the whole audience has buzzed, the talk is over. Until then, the speaker earns %s points per second.

[img width=44 height=44 color=#1b1e24]res://assets/icons/lucide/venetian-mask.svg[/img]  [b]6. Vote[/b]
[center][img width=860]res://assets/images/tutorial/vote.jpg[/img][/center]
Rank the best talks (not your own) and point out who you think the larper was. The player you accuse also counts as your last place. Streaming? Turn on Twitch mode in the settings: your chat fills the empty seats and gets its own larper vote.

[img width=44 height=44 color=#1b1e24]res://assets/icons/lucide/trophy.svg[/img]  [b]Points[/b]
[center][img width=860]res://assets/images/tutorial/scores.jpg[/img][/center]
• Your talk ranked 1st / 2nd / 3rd by a voter: %d / %d / %d
• Catching the larper: %d
• Larper: %d for each player fooled, +%d if fewer than half caught them
• Bonus awards at the end of the game: 3 random ones for what you did (most 1st places, most hacks, most headshots...), +%d each, ties all win
Hold Tab to see the live leaderboard.

%d rounds, %d to %d players. Highest score wins. Your score turns into XP: level up to unlock hats (click Customise in the main menu)."""


func show_rules() -> void:
	Sfx.play("ui_click")
	var r := Game.rules
	var text: String = tr(TUTORIAL) % [r.write_time, r.challenge_vote_points,
		r.research_time, r.talk_time, r.buzz_points_per_second,
		r.rank_points[0], r.rank_points[1], r.rank_points[2],
		r.found_larper_points, r.larper_fooled_points, r.larper_survive_bonus, BonusStars.POINTS,
		r.rounds, r.min_players, Net.MAX_PLAYERS]
	text = text.replace("color=#1b1e24", "color=#" + Office.INK.to_html(false))
	# La touche du classement telle que le joueur l'a (reattribuee, ou a la manette). "Tab" suivi
	# d'une lettre latine est un autre mot.
	text = RegEx.create_from_string("\\bTab(?![a-z])").sub(text, TalkHud.key_label(&"leaderboard"), true)
	_tutorial_pages = tutorial_pages(text)
	assert(_tutorial_pages.size() == 9, "Tutoriel : une traduction a perdu une ligne vide entre deux etapes")
	open()  # avant la page : sa mise en page passe avant _fit_tutorial_page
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
		close()
	else:
		_show_tutorial_page(_tutorial_page + step)


func _show_tutorial_page(page: int) -> void:
	_tutorial_page = clampi(page, 0, _tutorial_pages.size() - 1)
	_tutorial_text.text = _tutorial_pages[_tutorial_page]
	_fit_tutorial_page.call_deferred()
	_tutorial_prev.disabled = _tutorial_page == 0
	var last := _tutorial_page == _tutorial_pages.size() - 1
	_tutorial_next.text = tr("Got it!") if last else tr("Next")
	# Barre d'etapes : courante en encre, passees et a venir en transparence.
	for child in _tutorial_dots.get_children():
		child.free()  # tout de suite : queue_free laisserait l'ancienne barre une image de plus
	for i in _tutorial_pages.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(44 if i == _tutorial_page else 28, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Color(Office.INK, 1.0 if i == _tutorial_page else 0.55 if i < _tutorial_page else 0.2)
		_tutorial_dots.add_child(dot)


## L'image de la page retrecit jusqu'a ce que tout tienne sans defiler (certaines langues sont longues).
func _fit_tutorial_page() -> void:
	var text := _tutorial_pages[_tutorial_page]
	for width in range(860, 360, -40):
		_tutorial_text.text = text.replace("[img width=860]", "[img width=%d]" % width)
		if _tutorial_text.get_content_height() <= _tutorial_text.size.y:
			break
	_tutorial_text.scroll_to_line(0)
