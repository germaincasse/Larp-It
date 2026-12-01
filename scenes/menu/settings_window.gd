class_name SettingsWindow
extends OsWindow
## Fenetre des parametres du joueur, rangee en pages (onglets a gauche) :
##   - General : langue, balancement de la tete reduit ;
##   - Display : plein ecran, synchro verticale, limite d'images, champ de vision, compteur de FPS ;
##   - Audio : volumes, chat vocal (micro, gain, volume des voix) ;
##   - Controls : vitesse de la souris, touches du clavier et boutons de la souris reattribuables ;
##   - Twitch : mode Twitch, sa chaine, messages du public, chat en jeu.
## Chaque reglage est applique et enregistre tout de suite (voir Profile) : pas de bouton
## de validation. La scene peut etre posee dans n'importe quel ecran.

## Le joueur a choisi une autre langue : les textes ecrits par code sont a refaire.
signal language_changed

## Nom de chaque langue, ecrit dans cette langue (jamais traduit).
const LANGUAGE_NAMES: Dictionary = {
	"en": "English", "fr": "Français", "zh_CN": "简体中文", "ru": "Русский", "es": "Español",
	"pt_BR": "Português (Brasil)", "de": "Deutsch", "ja": "日本語", "pl": "Polski", "ko": "한국어",
}

## Choix du menu "FPS limit", 0 = aucune limite.
const FPS_LIMITS: PackedInt32Array = [0, 30, 60, 120, 144, 165, 240]

## Duree d'affichage du message "touche deja prise", en secondes.
@export var conflict_message_time: float = 2.5
## Couleur du message "touche deja prise".
@export var conflict_color: Color = Color(1, 0.45, 0.45)

@onready var _tabs: Array[Button] = [%GeneralTab, %DisplayTab, %AudioTab, %ControlsTab, %TwitchTab]
@onready var _pages: Array[Control] = [%GeneralPage, %DisplayPage, %AudioPage, %ControlsPage, %TwitchPage]
@onready var _language: OptionButton = %LanguageOption
@onready var _master: HSlider = %MasterSlider
@onready var _music: HSlider = %MusicSlider
@onready var _sounds: HSlider = %SoundsSlider
@onready var _mouse: HSlider = %MouseSlider
@onready var _fullscreen: CheckButton = %FullscreenCheck
@onready var _vsync: CheckButton = %VsyncCheck
@onready var _max_fps: OptionButton = %MaxFpsOption
@onready var _fov: HSlider = %FovSlider
@onready var _show_fps: CheckButton = %ShowFpsCheck
@onready var _voice: CheckButton = %VoiceCheck
@onready var _mic_option: OptionButton = %MicOption
@onready var _mic_gain: HSlider = %MicGainSlider
@onready var _voice_volume: HSlider = %VoiceVolumeSlider
@onready var _twitch_mode: CheckButton = %TwitchModeCheck
@onready var _twitch_row: Control = %TwitchRow
@onready var _twitch: LineEdit = %TwitchEdit
@onready var _show_chat: CheckButton = %ShowChatCheck
@onready var _shouts: CheckButton = %ShoutsCheck
@onready var _key_grid: Container = %KeyGrid
@onready var _key_message: Label = %KeyMessage
@onready var _reset_keys: Button = %ResetKeysButton

## Action dont on attend la nouvelle touche, &"" sinon.
var _listening: StringName = &""
var _message_timer: SceneTreeTimer
## Message de conflit affiche, "" sinon.
var _conflict_text := ""


func _ready() -> void:
	super()
	for i in _tabs.size():
		_tabs[i].pressed.connect(show_page.bind(i))
	show_page(0)
	for code in Profile.LANGUAGES:
		_language.add_item(str(LANGUAGE_NAMES.get(code, code)))
	_language.select(maxi(Profile.LANGUAGES.find(Profile.language), 0))
	_language.item_selected.connect(_on_language_selected)
	_bind_slider(_master, Profile.master_volume, Profile.set_master_volume, "%d%%", 100.0)
	_bind_slider(_music, Profile.music_volume, Profile.set_music_volume, "%d%%", 100.0)
	_bind_slider(_sounds, Profile.sfx_volume, Profile.set_sfx_volume, "%d%%", 100.0)
	# Un petit son en relachant le curseur, pour entendre le volume choisi.
	_sounds.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_master.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_bind_slider(_mouse, Profile.mouse_sensitivity, Profile.set_mouse_sensitivity, "%.2fx", 1.0)
	_bind_slider(_fov, Profile.field_of_view, Profile.set_field_of_view, "%d°", 1.0)
	_bind_slider(_mic_gain, Profile.mic_gain, Profile.set_mic_gain, "%d%%", 100.0)
	_bind_slider(_voice_volume, Profile.voice_volume, Profile.set_voice_volume, "%d%%", 100.0)
	_bind_toggle(_fullscreen, Profile.fullscreen, Profile.set_fullscreen)
	_bind_toggle(_vsync, Profile.vsync, Profile.set_vsync)
	_bind_toggle(_show_fps, Profile.show_fps, Profile.set_show_fps)
	_bind_toggle(_voice, Profile.voice_enabled, Profile.set_voice_enabled)
	_bind_toggle(_show_chat, Profile.show_chat, Profile.set_show_chat)
	_bind_toggle(_shouts, Profile.crowd_shouts, Profile.set_crowd_shouts)
	for limit in FPS_LIMITS:
		_max_fps.add_item(tr("Unlimited") if limit == 0 else str(limit))
	_max_fps.select(maxi(FPS_LIMITS.find(Profile.max_fps), 0))
	_max_fps.item_selected.connect(func(index: int) -> void: Profile.set_max_fps(FPS_LIMITS[index]))
	# F3 change aussi ce reglage : la case suit.
	Profile.changed.connect(func() -> void: _show_fps.set_pressed_no_signal(Profile.show_fps))
	var devices := AudioServer.get_input_device_list()
	for device in devices:
		_mic_option.add_item(tr("System default") if device == "Default" else device)
	_mic_option.select(maxi(devices.find(Profile.mic_device), 0))
	_mic_option.item_selected.connect(func(index: int) -> void: Profile.set_mic_device(devices[index]))
	# Chaine Twitch : enregistree a la validation ou en quittant le champ (pas a chaque lettre,
	# l'autoload Twitch se reconnecterait a chaque frappe).
	_twitch.text = Profile.twitch_channel
	# Mode Twitch : sans lui, le champ de la chaine est cache et la chaine n'est pas lue.
	_twitch_mode.button_pressed = Profile.twitch_mode
	_twitch_row.visible = Profile.twitch_mode
	_twitch_mode.toggled.connect(func(enabled: bool) -> void:
		Profile.set_twitch_mode(enabled)
		_twitch_row.visible = enabled
		Net.send_twitch_channel())
	_twitch.text_submitted.connect(_on_twitch_entered)
	_twitch.focus_exited.connect(func() -> void: _on_twitch_entered(_twitch.text))
	for row in _key_grid.get_children():
		var button := row.get_node("HBox/Key") as Button
		button.pressed.connect(_start_listening.bind(StringName(row.name)))
		# Un bouton de souris lie s'affiche en icone, centree comme le serait la lettre.
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reset_keys.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_stop_listening()
		Profile.reset_key_bindings())
	Profile.bindings_changed.connect(_refresh_keys)
	_refresh_keys()
	closed.connect(_stop_listening)


## Montre une page (0 General, 1 Display, 2 Audio, 3 Controls, 4 Twitch).
func show_page(index: int) -> void:
	_stop_listening()
	for i in _pages.size():
		_pages[i].visible = i == index
		_tabs[i].set_pressed_no_signal(i == index)


func page_count() -> int:
	return _pages.size()


## Allume le mode Twitch (carte du menu) et ouvre les parametres sur le champ de la chaine.
func enable_twitch_mode() -> void:
	_twitch_mode.button_pressed = true  # toggled : enregistre, montre le champ, partage la chaine
	show_page(_pages.find(%TwitchPage))
	open()
	_twitch.grab_focus.call_deferred()


## Curseur : valeur du profil, enregistrement a chaque changement, valeur lisible a droite
## (noeud "Value" voisin, `format` applique a la valeur multipliee par `factor`).
func _bind_slider(slider: HSlider, value: float, setter: Callable, format: String, factor: float) -> void:
	var label := slider.get_parent().get_node_or_null("Value") as Label
	slider.value = value
	var show_value := func(new_value: float) -> void:
		if label != null:
			label.text = format % snappedf(new_value * factor, 0.01)
	show_value.call(slider.value)
	slider.value_changed.connect(func(new_value: float) -> void:
		setter.call(new_value)
		show_value.call(new_value))


func _bind_toggle(toggle: CheckButton, pressed: bool, setter: Callable) -> void:
	toggle.button_pressed = pressed
	toggle.toggled.connect(setter)


## Le bouton de la touche attend la prochaine touche du clavier ou le prochain bouton de la
## souris (Echap annule).
func _start_listening(action: StringName) -> void:
	Sfx.play("ui_click")
	_listening = action
	_conflict_text = ""
	_refresh_keys()


func _stop_listening() -> void:
	if _listening == &"":
		return
	_listening = &""
	_conflict_text = ""
	_refresh_keys()


func _input(event: InputEvent) -> void:
	super(event)
	if _listening == &"" or not is_visible_in_tree():
		return
	# Un bouton de souris se lie aussi (prendre au clic gauche, lancer au clic droit) : seul
	# Echap annule l'attente. La molette defile la page, elle ne se lie pas.
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	if button != null and (not button.pressed or not Profile.is_bindable_code(Profile.event_code(button))):
		return
	if key != null and (not key.pressed or key.echo):
		return
	if key == null and button == null:
		return
	# L'evenement ne doit pas faire marcher le joueur, cliquer dans la fenetre ni fermer le menu Echap.
	get_viewport().set_input_as_handled()
	var code := Profile.event_code(event)
	if code == KEY_ESCAPE:
		_stop_listening()
		return
	# Touche deja prise : refusee (pas d'echange, il pourrait creer un autre doublon), on
	# attend une autre touche.
	var taken := Profile.set_key_binding(_listening, code)
	if taken != &"":
		Sfx.play("ui_error")
		_show_conflict(tr("Already used: %s") % _action_name(taken))
		return
	Sfx.play("ui_click")
	_stop_listening()


## Ecrit la touche de chaque action sur son bouton ("..." pendant l'attente), ou l'icone du
## bouton de souris (clic gauche, droit, du milieu).
func _refresh_keys() -> void:
	if not is_node_ready():
		return
	for row in _key_grid.get_children():
		var action := StringName(row.name)
		var button := row.get_node("HBox/Key") as Button
		var waiting := action == _listening
		var code := Profile.bound_key(action)
		var icon: Texture2D = null if waiting else TalkHud.mouse_icon(code)
		button.set_pressed_no_signal(waiting)
		button.icon = icon
		if waiting:
			button.text = "..."
		else:
			button.text = "" if icon != null else TalkHud.code_name(code)
	_reset_keys.disabled = Profile.key_bindings.is_empty()
	_update_key_message()


## Message a cote du titre "Keyboard" : le conflit en rouge, sinon l'invite pendant l'attente.
func _update_key_message() -> void:
	if _conflict_text != "":
		_key_message.text = _conflict_text
		_key_message.add_theme_color_override("font_color", conflict_color)
	else:
		_key_message.text = tr("Press a key") if _listening != &"" else ""
		_key_message.remove_theme_color_override("font_color")


## Nom affiche d'une action : le texte de sa ligne, ou son identifiant hors de la liste.
func _action_name(action: StringName) -> String:
	var row := _key_grid.get_node_or_null(NodePath(String(action)))
	if row != null:
		return tr((row.get_node("HBox/Label") as Label).text)
	return String(action)


func _show_conflict(text: String) -> void:
	_conflict_text = text
	_update_key_message()
	_message_timer = get_tree().create_timer(conflict_message_time, true, true)
	var timer := _message_timer
	timer.timeout.connect(func() -> void:
		if _message_timer == timer:
			_conflict_text = ""
			_update_key_message())


## En partie, les autres joueurs lisent aussi cette chaine (Net la partage).
func _on_twitch_entered(text: String) -> void:
	Profile.set_twitch_channel(text)
	Net.send_twitch_channel()


func _on_language_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_language(Profile.LANGUAGES[index])
	language_changed.emit()
	_refresh_keys()
