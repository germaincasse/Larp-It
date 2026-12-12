extends HackEffect
## Perte du Wi-Fi (idee de Lou, retravaillee) : pas un hack du larpeur. Plus un joueur se fait
## hacker, plus il risque de perdre le Wi-Fi, lui seul (Game._roll_wifi_drop). Il doit se lever,
## trouver son code, a sa couleur, sur un routeur de la salle des serveurs (ServerRoom), puis
## revenir le taper ici.
##
## Il couvre tout l'ecran du PC : ni page ni notes tant que le code n'est pas tape. Derriere, rien
## n'arrive plus non plus (Browser.set_offline).

## Code du banc d'essai des hacks, ou il n'y a ni hote ni routeur.
const SANDBOX_CODE := "123456"
const OFFLINE_REASON := &"wifi"

@onready var _box: Control = %Box
@onready var _password: LineEdit = %Password
@onready var _connect: Button = %ConnectButton

var _shake: Tween


func _start() -> void:
	# Pas un hack du larpeur : il peut toujours en lancer sur ce PC (Game compte les hacks actifs).
	remove_from_group(&"active_hacks")
	if not Net.is_active():
		Game.wifi_codes = {multiplayer.get_unique_id(): SANDBOX_CODE}
	(%Icon as TextureRect).self_modulate = Net.player_color(Net.local_id())  # la couleur a chercher
	browser.set_offline(true, OFFLINE_REASON)
	Game.wifi_changed.connect(_on_wifi_changed)
	_password.text_submitted.connect(func(_text: String) -> void: _try_connect())
	_connect.pressed.connect(_try_connect)
	# Plus rien ne doit s'ecrire dans les fenetres cachees. Le champ ne prend pas le clavier tout de
	# suite : les fleches font ainsi se lever. De retour a son PC, il est pret a taper.
	if _focus_is_ours():
		get_viewport().gui_release_focus()
	visibility_changed.connect(_focus_password)
	Sfx.play("notify", -8.0)


## Revenu (code tape) ou fin de la recherche (Game._reset_wifi) : le panneau s'en va.
func _on_wifi_changed() -> void:
	if Game.wifi_connected:
		finish()


func _focus_password() -> void:
	if is_visible_in_tree() and _focus_is_ours():
		_password.grab_focus()


## Le clavier est libre ou au bureau, pas au chat ni au menu Echap.
func _focus_is_ours() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus == null or desktop.is_ancestor_of(focus)


func _try_connect() -> void:
	if Game.join_wifi(_password.text):
		Sfx.play("ui_startup", -8.0)
		finish()
		return
	Sfx.play("ui_error", -6.0)
	_password.select_all()
	_password.grab_focus()
	if _shake != null:
		_shake.kill()
	_shake = create_tween()
	for x: float in [-12.0, 12.0, -7.0, 7.0, 0.0]:
		_shake.tween_property(_box, "offset_transform_position:x", x, 0.05)


func _cleanup() -> void:
	if Game.wifi_changed.is_connected(_on_wifi_changed):
		Game.wifi_changed.disconnect(_on_wifi_changed)
	if is_instance_valid(browser) and not browser.is_queued_for_deletion():
		browser.set_offline(false, OFFLINE_REASON)
