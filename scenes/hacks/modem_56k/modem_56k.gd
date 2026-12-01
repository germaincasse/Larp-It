extends HackEffect
## Hack "Modem 56K" : pendant `duration` secondes, la connexion du PC de la victime retombe
## en 1998. Retour de Germain : seul ce qui arrive APRES le hack est ralenti, comme une
## vraie connexion qui s'effondre d'un coup. La page deja affichee reste lisible et
## utilisable telle quelle.
##
## Ce qui est ralenti :
##   - toute page ouverte ensuite (lien, recherche, precedent, suivant, rechargement) :
##     un temps de connexion, puis les blocs arrivent par paquets, de haut en bas (textes
##     lettre par lettre, lignes de resultats une a une) ;
##   - les images pas encore arrivees, y compris celles de la page deja affichee : elles
##     se dessinent de haut en bas, par bandes.
## La barre d'etat du navigateur montre le transfert. A la fin du hack, le debit remonte :
## ce qui restait a recevoir arrive en un instant, puis le hack se retire.
##
## Le hack n'est pas colle a une page (HackDef.Kind.OVERLAY) : il doit survivre aux
## navigations. Son indicateur est deplace dans la zone de page du navigateur pour suivre
## la fenetre, sans passer devant les autres fenetres.
##
## Ecran vu par le larpeur : tant que le texte d'une page ouverte pendant le hack arrive,
## la barre de chargement du navigateur est visible, donc Browser.get_screen_view() annonce
## une page en chargement. Le larpeur voit la page au moment ou la victime l'a en entier.

## Duree (secondes) pendant laquelle la connexion est mauvaise.
@export var duration: float = 25.0
## Debit moyen simule, en octets par seconde (un vrai 56K plafonnait vers 5 Ko/s).
@export var bytes_per_second: float = 2200.0
## Les octets arrivent par paquets, a cet intervalle (secondes) : l'affichage saccade.
@export var packet_interval: float = 0.22
## Probabilite qu'un paquet n'arrive pas (la ligne cale), et duree de ces calages.
@export_range(0.0, 1.0) var stall_chance: float = 0.12
@export var stall_seconds: Vector2 = Vector2(0.4, 1.4)
## Attente (secondes) avant le premier octet d'une page ouverte pendant le hack.
@export var latency: Vector2 = Vector2(1.0, 2.0)
## Octets "de balises" comptes en plus du texte de chaque bloc.
@export var text_overhead: int = 120
## Poids d'un bloc sans texte (ligne de resultat, bouton...).
@export var block_bytes: int = 450
## Poids d'une image : octets par pixel, borne par `image_bytes`.
@export var image_bytes_per_pixel: float = 0.05
@export var image_bytes: Vector2i = Vector2i(6000, 22000)
## Hauteur (pixels de l'image) d'une bande dessinee d'un coup.
@export var image_band: int = 12
## Multiplicateur du debit une fois le hack termine : la fin du chargement arrive vite.
@export var end_speedup: float = 40.0
## Materiau qui dessine une image de haut en bas (duplique pour chaque image).
@export var reveal_material: ShaderMaterial


## Un bloc de la page en cours de reception.
class Transfer:
	var node: Control
	## Label ou RichTextLabel ecrit au fur et a mesure (null si le bloc arrive d'un coup).
	var text: Control
	var image_rect: TextureRect
	var caption: Label
	var material: ShaderMaterial
	var old_material: Material
	var image_height := 1
	var image_cost := 0
	var bytes := 1
	var received := 0.0
	## Fait partie d'une page ouverte pendant le hack (et pas d'une image arrivee en retard).
	var opens_page := false


var _queue: Array[Transfer] = []
## Blocs de la page affichee deja vus : laisses tels quels ou mis dans la file.
var _known: Dictionary = {}
var _time_left := 0.0
var _ending := false
var _latency_left := 0.0
var _packet_left := 0.0
var _stalled := false
var _budget := 0.0
var _total_bytes := 0.0
var _received_bytes := 0.0
var _led_left := 0.0
var _speed_timer := 0.0
var _speed_bytes := 0.0

## Barre d'etat du navigateur : on n'y touche que tant que le navigateur ne l'a pas reprise.
var _status: Label
var _bar: ProgressBar
var _owns_status := false
var _owns_bar := false
var _last_status := ""

@onready var _overlay: Control = %BrowserOverlay
@onready var _speed_label: Label = %SpeedLabel
@onready var _led: Control = %Led


func _start() -> void:
	Sfx.play("modem_dialup")
	_time_left = duration
	_status = browser.get_node(^"%StatusLabel") as Label
	_bar = browser.get_node(^"%LoadingBar") as ProgressBar
	# Ce qui est deja a l'ecran est arrive avant le hack : on n'y touche pas.
	for block in browser.get_page_blocks():
		_known[block] = true
	browser.page_changed.connect(_on_page_changed)
	_overlay.reparent(browser.page_hack_layer.get_parent(), false)
	_refresh_speed()


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	_time_left -= delta
	if _time_left <= 0.0 and not _ending:
		_ending = true
		_latency_left = 0.0
		_packet_left = 0.0
	var busy := _browser_busy()
	if _ending and (_queue.is_empty() or busy):
		finish()
		return
	if not busy:
		_collect_late_blocks()
		_receive(delta)
		_show_progress()
	_animate_indicator(delta)


## Une nouvelle page vient de s'afficher : tout son contenu reste a recevoir.
func _on_page_changed(_url: String) -> void:
	if is_queued_for_deletion():
		return
	_restore_all()
	_known.clear()
	_total_bytes = 0.0
	_received_bytes = 0.0
	_budget = 0.0
	# Un calage de la page precedente ne doit pas retarder celle-ci en plus de la connexion.
	# La connexion compte comme un calage : le premier paquet qui la suit arrive toujours.
	_packet_left = 0.0
	_stalled = true
	# Le navigateur vient de remettre sa barre d'etat a "Done" : elle n'est plus a nous.
	_owns_bar = false
	_owns_status = false
	_latency_left = 0.0 if _ending else rng.randf_range(latency.x, latency.y)
	for block in browser.get_page_blocks():
		_known[block] = true
		_enqueue(block, true)
	_show_progress()


## Le navigateur charge lui-meme une page (il a ecrit dans sa barre d'etat) : on le laisse
## faire, la page arrivera par page_changed.
func _browser_busy() -> bool:
	if _owns_status and _status.text != _last_status:
		_owns_status = false
		if _owns_bar:
			_owns_bar = false
			_bar.indeterminate = true
	return _bar.visible and not _owns_bar


## Images qui finissent de se telecharger apres coup : elles arrivent aussi par le modem.
func _collect_late_blocks() -> void:
	for block in browser.get_page_blocks():
		if not _known.has(block):
			_known[block] = true
			_enqueue(block, false)


func _enqueue(block: Control, opens_page: bool) -> void:
	var transfer := Transfer.new()
	transfer.node = block
	transfer.opens_page = opens_page
	var page_block := block as PageBlock
	if page_block != null and page_block.image_rect != null and page_block.image_rect.texture != null:
		var image_size := page_block.image_rect.texture.get_size()
		transfer.image_rect = page_block.image_rect
		transfer.image_height = maxi(int(image_size.y), 1)
		transfer.image_cost = clampi(int(image_size.x * image_size.y * image_bytes_per_pixel), image_bytes.x, image_bytes.y)
		transfer.bytes = transfer.image_cost
		transfer.old_material = transfer.image_rect.material
		transfer.material = reveal_material.duplicate() as ShaderMaterial
		transfer.image_rect.material = transfer.material
		if page_block.caption_label != null and page_block.caption_label.visible:
			transfer.caption = page_block.caption_label
			transfer.bytes += transfer.caption.text.length()
	elif page_block != null:
		transfer.text = page_block.text_label if page_block.text_label != null else page_block.heading_label
	elif block is Label or block is RichTextLabel:
		transfer.text = block
	if transfer.image_rect == null:
		if transfer.text != null:
			transfer.bytes = _text_length(transfer.text) + text_overhead
		else:
			transfer.bytes = block_bytes
	_queue.append(transfer)
	_total_bytes += transfer.bytes
	_apply(transfer)


func _text_length(text: Control) -> int:
	if text is RichTextLabel:
		return (text as RichTextLabel).get_parsed_text().length()
	return (text as Label).text.length()


## Les octets arrivent par paquets, et la ligne cale de temps en temps.
func _receive(delta: float) -> void:
	if _queue.is_empty():
		_budget = 0.0
		return
	if _latency_left > 0.0:
		_latency_left -= delta
		return
	_packet_left -= delta
	if _packet_left <= 0.0:
		# Jamais deux calages de suite : la page finit par arriver, meme lentement.
		_stalled = not _ending and not _stalled and rng.randf() < stall_chance
		if _stalled:
			_packet_left = rng.randf_range(stall_seconds.x, stall_seconds.y)
		else:
			_packet_left = packet_interval
			var rate := bytes_per_second * (end_speedup if _ending else 1.0)
			_budget += rate * packet_interval * rng.randf_range(0.6, 1.4)
	while _budget > 0.0 and not _queue.is_empty():
		var transfer := _queue[0]
		if not is_instance_valid(transfer.node):
			_queue.pop_front()
			continue
		var taken := minf(_budget, transfer.bytes - transfer.received)
		transfer.received += taken
		_budget -= taken
		_received_bytes += taken
		_speed_bytes += taken
		_led_left = 0.08
		if transfer.received >= transfer.bytes:
			_restore(transfer)
			_queue.pop_front()
		else:
			_apply(transfer)
	if _queue.is_empty():
		_budget = 0.0


## Affiche ce qui est deja recu d'un bloc.
func _apply(transfer: Transfer) -> void:
	if not is_instance_valid(transfer.node):
		return
	var ratio := clampf(transfer.received / maxf(transfer.bytes, 1.0), 0.0, 1.0)
	if transfer.image_rect != null:
		var image_ratio := clampf(transfer.received / maxf(transfer.image_cost, 1.0), 0.0, 1.0)
		# Par bandes entieres de pixels, comme une image qui arrive ligne par ligne.
		var rows := floorf(image_ratio * transfer.image_height / image_band) * image_band
		transfer.material.set_shader_parameter(&"reveal", clampf(rows / transfer.image_height, 0.0, 1.0))
		if is_instance_valid(transfer.caption):
			transfer.caption.visible_ratio = 0.0 if image_ratio < 1.0 else ratio
	elif transfer.text != null:
		transfer.text.set(&"visible_ratio", ratio)
	else:
		# Un bloc sans texte n'apparait que complet.
		transfer.node.modulate.a = 0.0


func _restore(transfer: Transfer) -> void:
	if not is_instance_valid(transfer.node):
		return
	transfer.node.modulate.a = 1.0
	if is_instance_valid(transfer.text):
		transfer.text.set(&"visible_ratio", 1.0)
	if is_instance_valid(transfer.image_rect) and transfer.image_rect.material == transfer.material:
		transfer.image_rect.material = transfer.old_material
	if is_instance_valid(transfer.caption):
		transfer.caption.visible_ratio = 1.0


func _restore_all() -> void:
	for transfer in _queue:
		_restore(transfer)
	_queue.clear()


## Barre d'etat du navigateur : la barre de chargement tant que le texte d'une page ouverte
## pendant le hack arrive, le compte des Ko tant qu'il reste quelque chose a recevoir.
func _show_progress() -> void:
	var page_loading := false
	for transfer in _queue:
		if transfer.opens_page:
			page_loading = true
			break
	if page_loading:
		_owns_bar = true
		_bar.visible = true
		_bar.indeterminate = false
		_bar.value = 100.0 * _received_bytes / maxf(_total_bytes, 1.0)
	elif _owns_bar:
		_owns_bar = false
		_bar.visible = false
		_bar.indeterminate = true
	if not _queue.is_empty():
		if _latency_left > 0.0:
			_write_status(tr("Connecting..."))
		else:
			_write_status("%s  %d / %d KB" % [tr("Loading..."), ceili(_received_bytes / 1000.0), ceili(_total_bytes / 1000.0)])
	elif _owns_status:
		_owns_status = false
		_status.text = "Done"


func _write_status(text: String) -> void:
	_status.text = text
	_last_status = text
	_owns_status = true


func _animate_indicator(delta: float) -> void:
	# La diode clignote quand des octets arrivent, comme celle d'un vrai modem.
	_led_left -= delta
	_led.modulate.a = 1.0 if _led_left > 0.0 else 0.25
	_speed_timer += delta
	if _speed_timer >= 0.7:
		_refresh_speed()


func _refresh_speed() -> void:
	var measured := _speed_bytes / maxf(_speed_timer, 0.01)
	_speed_timer = 0.0
	_speed_bytes = 0.0
	# Hors transfert, on affiche le debit de la ligne ; ligne calee, zero.
	var shown := measured
	if _queue.is_empty() or _latency_left > 0.0:
		shown = rng.randf_range(1600.0, 2600.0)
	elif _stalled:
		shown = 0.0
	_speed_label.text = tr("56K: %s KB/s") % _decimal(shown / 1000.0)


func _cleanup() -> void:
	if is_instance_valid(browser) and browser.page_changed.is_connected(_on_page_changed):
		browser.page_changed.disconnect(_on_page_changed)
	_restore_all()
	if is_instance_valid(_bar) and _owns_bar:
		_bar.visible = false
		_bar.indeterminate = true
	if is_instance_valid(_status) and _owns_status and _status.text == _last_status:
		_status.text = "Done"
	_owns_bar = false
	_owns_status = false
	# L'indicateur vit dans le navigateur depuis _start : il ne part pas tout seul avec nous.
	if is_instance_valid(_overlay):
		_overlay.queue_free()


## Nombre a une decimale : point en anglais et langues asiatiques, virgule ailleurs.
func _decimal(value: float) -> String:
	var text := String.num(value, 1)
	if not TranslationServer.get_locale().left(2) in ["en", "zh", "ja", "ko"]:
		text = text.replace(".", ",")
	return text
