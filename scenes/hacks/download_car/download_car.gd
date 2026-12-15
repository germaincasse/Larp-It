extends HackEffect
## Hack "Telechargement" : une fausse fenetre "Telechargement de voiture.exe" bloque
## l'ecran une douzaine de secondes. La barre avance par a-coups, recule une fois (la
## fenetre tressaute), reste coincee a 99 %, le temps restant n'a aucun sens, et le
## bouton Annuler repond "Non.". Tres peu de texte (consigne de Germain) : des icones,
## une barre et des chiffres.
##
## Le deroulement se regle dans `timeline` : chaque point est (seconde, pourcentage).
## Entre deux points, la barre avance par petits sauts.

## Deroule du telechargement : x = temps en secondes, y = pourcentage affiche.
@export var timeline: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, 0.0), Vector2(1.0, 3.0), Vector2(1.8, 3.0), Vector2(2.6, 21.0),
	Vector2(3.6, 22.0), Vector2(4.4, 47.0), Vector2(5.2, 64.0), Vector2(5.5, 38.0),
	Vector2(6.6, 41.0), Vector2(7.8, 83.0), Vector2(8.4, 99.0), Vector2(11.6, 99.0),
	Vector2(11.8, 100.0),
])
## Intervalle (secondes) entre deux sauts de la barre.
@export var step_interval: float = 0.22
## Intervalle (secondes) entre deux changements du temps restant.
@export var eta_interval: float = 0.8
## Delai (secondes) entre la fin du telechargement et la fermeture de la fenetre.
@export var close_delay: float = 1.8
## Temps restants absurdes, tires au hasard.
@export var eta_texts: PackedStringArray = PackedStringArray([
	"4 s", "37 years", "2 days", "-3 min", "12 h", "999 years", "0.5 s", "1 year",
])
## Reponses successives du bouton Annuler.
@export var cancel_answers: PackedStringArray = PackedStringArray(["No.", "No!", "NO.", "Never."])

var _elapsed := 0.0
var _step_timer := 0.0
var _eta_timer := 0.0
var _shown_percent := 0.0
var _went_back := false
var _done := false
var _cancel_count := 0

@onready var _window: OsWindow = %DownloadWindow
@onready var _bar: ProgressBar = _window.get_node("%Bar")
@onready var _percent: Label = _window.get_node("%Percent")
@onready var _eta: Label = _window.get_node("%Eta")
@onready var _speed: Label = _window.get_node("%Speed")
@onready var _cancel: Button = _window.get_node("%CancelButton")
@onready var _open: Button = _window.get_node("%OpenButton")
@onready var _icon: Control = _window.get_node("%TransferIcon")


func _start() -> void:
	_window.open()
	_cancel.pressed.connect(_on_cancel)
	_set_percent(0.0)
	_eta.text = tr("Left: ...")


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	if _done:
		return
	_elapsed += delta
	# L'icone de transfert sautille pour faire "occupe".
	_icon.offset_transform_rotation = sin(_elapsed * 9.0) * 0.12
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = step_interval * rng.randf_range(0.5, 1.6)
		_advance()
	_eta_timer -= delta
	if _eta_timer <= 0.0:
		_eta_timer = eta_interval
		_refresh_eta()


## Fait sauter la barre vers la valeur prevue par la timeline.
func _advance() -> void:
	var target := _timeline_value(_elapsed)
	if target < _shown_percent - 5.0 and not _went_back:
		_went_back = true
		Sfx.play("ui_error", -6.0)
		_jolt_window()
	_set_percent(target)
	if _shown_percent >= 100.0:
		_complete()


func _timeline_value(time: float) -> float:
	if timeline.is_empty():
		return 100.0
	for i in range(1, timeline.size()):
		if time < timeline[i].x:
			var from := timeline[i - 1]
			var to := timeline[i]
			var ratio := (time - from.x) / maxf(to.x - from.x, 0.001)
			return floorf(lerpf(from.y, to.y, ratio))
	return timeline[timeline.size() - 1].y


func _set_percent(value: float) -> void:
	_shown_percent = value
	_bar.value = value
	_percent.text = "%d %%" % int(value)
	var copied := value / 100.0 * 1250.0
	_speed.text = tr("%d / 1,250 MB") % int(copied)


func _refresh_eta() -> void:
	if _shown_percent >= 99.0:
		_eta.text = tr("Left: almost")
		return
	_eta.text = tr("Left: %s") % tr(eta_texts[rng.randi() % eta_texts.size()])


func _complete() -> void:
	_done = true
	_icon.offset_transform_rotation = 0.0
	_window.title = tr("Done!")
	_eta.text = tr("Left: 0 s")
	_cancel.text = tr("Close")
	_open.disabled = false
	Sfx.play("download_done")
	var tween := create_tween()
	tween.tween_interval(close_delay)
	tween.tween_callback(finish)


func _on_cancel() -> void:
	if _done:
		finish()
		return
	_cancel.text = tr(cancel_answers[mini(_cancel_count, cancel_answers.size() - 1)])
	_cancel_count += 1
	Sfx.play("ui_error", -6.0)


## Le recul de la barre se voit aussi a la fenetre, qui tressaute (pas de texte).
func _jolt_window() -> void:
	_window.offset_transform_enabled = true
	var tween := create_tween()
	for offset_x: float in [-24.0, 21.0, -15.0, 9.0, 0.0]:
		tween.tween_property(_window, "offset_transform_position", Vector2(offset_x, 0.0), 0.05)
