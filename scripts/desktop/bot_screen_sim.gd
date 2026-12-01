class_name BotScreenSim
extends Node
## Ecran invente d'un bot, chez le larpeur seulement. Un bot n'envoie rien sur le reseau :
## ce simulateur nourrit son ScreenMirror avec une activite plausible, par les memes
## appels que l'ecran d'un vrai joueur (apply_layout, apply_page). Il tape une recherche,
## parcourt des resultats et des articles inventes (sites et titres imaginaires), fait
## defiler, prend des notes, deplace une fenetre de temps en temps.
## Deux larpeurs ne voient pas la meme chose : aucune importance.

enum Step { TYPE, SEARCH, RESULTS, OPEN, ARTICLE, READ }

## Secondes entre deux touches quand le bot tape sa recherche (minimum, maximum).
@export var typing_delay: Vector2 = Vector2(0.08, 0.22)
## Secondes entre deux actions (minimum, maximum).
@export var action_delay: Vector2 = Vector2(1.5, 3.5)
## Secondes d'affichage de "chargement" avant une page (minimum, maximum).
@export var loading_delay: Vector2 = Vector2(0.5, 1.3)
## Chance, a chaque action, de deplacer la consigne ou le bloc-notes.
@export_range(0.0, 1.0) var move_chance: float = 0.12

const _THEME := "Things nobody can explain"
const _TOPICS := [
	"the moon landing", "medieval bread", "giant squid", "volcano lightning", "lost cities",
	"ancient board games", "pigeon racing", "glowing fungi", "time zones", "the first robots",
	"deep sea vents", "sleepwalking", "desert ghost towns", "honey bees", "pirate radio",
	"ball lightning", "the history of soap", "talking parrots", "underground rivers", "comet tails",
]
const _QUERY_FORMS := ["%s", "%s facts", "history of %s", "is %s real", "%s explained", "why %s"]
const _SITE_HEADS := ["noodle", "marmot", "puddle", "quill", "pickle", "wobble", "crumb", "zebra", "fizz", "teapot"]
const _SITE_TAILS := ["facts", "lore", "notes", "digest", "corner", "almanac", "archive", "journal"]
const _SITE_ENDS := [".com", ".net", ".org", ".info"]
const _TITLE_FORMS := [
	"%s: everything you need to know", "The surprising story of %s", "10 strange facts about %s",
	"%s explained in five minutes", "What nobody tells you about %s", "A short guide to %s",
	"%s, myths and reality", "Why %s matters more than you think",
]
const _SENTENCES := [
	"Researchers first described %s more than a century ago, and opinions still differ.",
	"Most people know a little about %s, but the details are stranger than expected.",
	"Early accounts of %s were mostly letters, sketches and second hand stories.",
	"Today %s is studied by a small but very passionate community.",
	"One popular theory links %s to changes in climate and trade routes.",
	"Critics argue that the evidence about %s is thinner than it looks.",
	"Museums hold a handful of objects connected to %s.",
	"The word itself was borrowed from an older language and changed over time.",
	"A famous experiment in the 1970s tried to measure it, with mixed results.",
	"Several documentaries have covered %s, often with dramatic music.",
	"Locals tell visitors their own version of the story, usually with a twist.",
	"Nobody agrees on the exact numbers, but the trend is clear.",
]
const _HEADINGS := ["Origins", "How it works", "Famous cases", "Common myths", "In popular culture", "See also"]
const _NOTE_FORMS := ["- %s: check dates", "- %s, ask the audience?", "- %s = big surprise", "- remember %s", "- %s (good intro)"]

## Miroir a nourrir, donne par la tuile avant d'ajouter le simulateur a l'arbre.
var mirror: ScreenMirror

var _rng := RandomNumberGenerator.new()
var _wait := 0.0
var _step := Step.TYPE
var _page_id := 0
var _view: Dictionary = {}
var _subject := ""
var _topic := ""
var _query := ""
var _typed := 0
var _results: Array[Dictionary] = []
var _article: Dictionary = {}
var _scroll := 0.0
var _notes := ""
var _windows: Array[Dictionary] = []
var _area := Vector2i.ZERO


func _ready() -> void:
	_rng.randomize()
	_topic = _pick(_TOPICS)
	_subject = _topic.capitalize()
	_wait = _rng.randf_range(0.2, 1.5)
	_windows = mirror.current_windows()
	_area = Vector2i(mirror.window_area())
	_show_page({"kind": "home", "address": "glouglou.com"})


func _process(delta: float) -> void:
	if not is_instance_valid(mirror):
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(action_delay.x, action_delay.y)
	match _step:
		Step.TYPE:
			_type_next_key()
		Step.SEARCH:
			_show_loading("glouglou.com/search?q=" + _query.uri_encode(), Step.RESULTS)
			_results = _make_results()
		Step.RESULTS:
			_scroll = 0.0
			_show_page({"kind": "results", "query": _query, "results": _results,
				"address": "glouglou.com/search?q=" + _query.uri_encode()})
			_step = Step.OPEN
		Step.OPEN:
			_article = _make_article()
			_show_loading(str(_article["address"]), Step.ARTICLE)
		Step.ARTICLE:
			_scroll = 0.0
			_show_page(_article)
			_step = Step.READ
		Step.READ:
			_read()
	if _rng.randf() < move_chance:
		_move_window()
	_send_layout()


func _type_next_key() -> void:
	if _typed == 0:
		_query = _pick(_QUERY_FORMS) % _topic
		_page_id = posmod(_page_id + 1, ScreenState.PAGE_ID_MODULO)
	_typed += 1
	_view = {"kind": "home", "query": _query.left(_typed), "address": "glouglou.com"}
	_send_page()
	_wait = _rng.randf_range(typing_delay.x, typing_delay.y)
	if _typed >= _query.length():
		_typed = 0
		_step = Step.SEARCH


## Lit l'article : il defile, avec une note de temps en temps. Ensuite retour aux memes
## resultats, ou nouvelle recherche.
func _read() -> void:
	var roll := _rng.randf()
	if roll < 0.55 and _scroll < 1.0:
		_scroll = minf(_scroll + _rng.randf_range(0.12, 0.3), 1.0)
	elif roll < 0.8:
		_notes = (_notes + _pick(_NOTE_FORMS) % _topic + "\n").right(ScreenState.MAX_NOTES)
		_raise(1)
		_send_page()
	elif _rng.randf() < 0.5:
		_step = Step.RESULTS
	else:
		_topic = _pick(_TOPICS)
		_step = Step.TYPE


func _make_results() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for _result in ScreenState.MAX_RESULTS:
		results.append({
			"title": _pick(_TITLE_FORMS) % _topic.capitalize(),
			"display": "%s/%s" % [_make_site(), _topic.replace(" ", "-")], "snippet": _sentence(),
		})
	return results


func _make_article() -> Dictionary:
	var blocks: Array = []
	for _heading in 3:
		blocks.append({"type": "h", "text": _pick(_HEADINGS)})
		for _paragraph in _rng.randi_range(1, 2):
			var sentences := PackedStringArray()
			for _sentence_index in _rng.randi_range(2, 4):
				sentences.append(_sentence())
			blocks.append({"type": "p", "text": " ".join(sentences)})
	var site := _make_site()
	return {
		"kind": "article", "title": _pick(_TITLE_FORMS) % _topic.capitalize(), "host": site,
		"blocks": blocks, "address": "https://%s/%s" % [site, _topic.replace(" ", "-")],
	}


func _sentence() -> String:
	var sentence := _pick(_SENTENCES)
	return sentence % _topic if sentence.contains("%s") else sentence


## Nom de site imaginaire : aucune vraie marque, aucun vrai site.
func _make_site() -> String:
	return "www.%s%s%s" % [_pick(_SITE_HEADS), _pick(_SITE_TAILS), _pick(_SITE_ENDS)]


func _move_window() -> void:
	var index := _rng.randi_range(1, 2)  # bloc-notes ou consigne : le navigateur reste en place
	var rect: Rect2 = _windows[index]["rect"]
	rect.position += Vector2(_rng.randf_range(-160.0, 160.0), _rng.randf_range(-90.0, 90.0))
	rect.position = rect.position.clamp(Vector2.ZERO, (Vector2(_area) - rect.size).max(Vector2.ZERO))
	_windows[index]["rect"] = rect
	_raise(index)


## Passe une fenetre devant les autres (rangs 0, 1, 2 du fond vers l'avant).
func _raise(index: int) -> void:
	var order: Array[int] = [0, 1, 2]
	order.sort_custom(func(a: int, b: int) -> bool: return int(_windows[a]["rank"]) < int(_windows[b]["rank"]))
	order.erase(index)
	order.append(index)
	for rank in order.size():
		_windows[order[rank]]["rank"] = rank


func _show_loading(address: String, next: Step) -> void:
	_show_page({"kind": "loading", "address": address})
	_step = next
	_wait = _rng.randf_range(loading_delay.x, loading_delay.y)


## Nouvelle page dans le navigateur, qui passe devant.
func _show_page(view: Dictionary) -> void:
	_page_id = posmod(_page_id + 1, ScreenState.PAGE_ID_MODULO)
	_view = view
	_raise(0)
	_send_page()


func _send_page() -> void:
	var page: Dictionary = ScreenState.make_page(_page_id, _view, _notes, _THEME, _subject)
	mirror.apply_page(ScreenState.clean_page(page))
	_send_layout()


func _send_layout() -> void:
	mirror.apply_layout(ScreenState.read_layout(ScreenState.pack_layout(_area, _windows, _scroll, _page_id)))


func _pick(list: Array) -> String:
	return str(list[_rng.randi() % list.size()])
