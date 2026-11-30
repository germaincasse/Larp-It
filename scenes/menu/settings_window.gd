class_name SettingsWindow
extends OsWindow
## Fenetre des parametres du joueur : langue (menu deroulant), volume general, de la musique
## et des sons, vitesse du regard a la souris, plein ecran, synchro verticale, limite d'images
## par seconde, champ de vision, compteur de FPS, chat vocal (micro, gain, volume des
## voix), balancement de la tete reduit, mode Twitch et sa chaine, chat en jeu, messages du public.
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

@onready var _language: OptionButton = %LanguageOption
@onready var _master: HSlider = %MasterSlider
@onready var _music: HSlider = %MusicSlider
@onready var _sounds: HSlider = %SoundsSlider
@onready var _mouse: HSlider = %MouseSlider
@onready var _fullscreen: CheckButton = %FullscreenCheck
@onready var _vsync: CheckButton = %VsyncCheck
@onready var _max_fps: OptionButton = %MaxFpsOption
@onready var _fov: HSlider = %FovSlider
@onready var _fov_value: Label = %FovValue
@onready var _show_fps: CheckButton = %ShowFpsCheck
@onready var _voice: CheckButton = %VoiceCheck
@onready var _mic_option: OptionButton = %MicOption
@onready var _mic_gain: HSlider = %MicGainSlider
@onready var _voice_volume: HSlider = %VoiceVolumeSlider
@onready var _bobbing: CheckButton = %BobbingCheck
@onready var _twitch_mode: CheckButton = %TwitchModeCheck
@onready var _twitch_row: Control = %TwitchRow
@onready var _twitch: LineEdit = %TwitchEdit
@onready var _show_chat: CheckButton = %ShowChatCheck
@onready var _shouts: CheckButton = %ShoutsCheck


func _ready() -> void:
	super()
	for code in Profile.LANGUAGES:
		_language.add_item(str(LANGUAGE_NAMES.get(code, code)))
	_language.select(maxi(Profile.LANGUAGES.find(Profile.language), 0))
	_music.value = Profile.music_volume
	_sounds.value = Profile.sfx_volume
	_mouse.value = Profile.mouse_sensitivity
	_fullscreen.button_pressed = Profile.fullscreen
	_voice.button_pressed = Profile.voice_enabled
	_language.item_selected.connect(_on_language_selected)
	_music.value_changed.connect(Profile.set_music_volume)
	_sounds.value_changed.connect(Profile.set_sfx_volume)
	# Un petit son en relachant le curseur, pour entendre le volume choisi.
	_sounds.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_mouse.value_changed.connect(Profile.set_mouse_sensitivity)
	_fullscreen.toggled.connect(Profile.set_fullscreen)
	_master.value = Profile.master_volume
	_master.value_changed.connect(Profile.set_master_volume)
	_master.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_vsync.button_pressed = Profile.vsync
	_vsync.toggled.connect(Profile.set_vsync)
	for limit in FPS_LIMITS:
		_max_fps.add_item(tr("Unlimited") if limit == 0 else str(limit))
	_max_fps.select(maxi(FPS_LIMITS.find(Profile.max_fps), 0))
	_max_fps.item_selected.connect(func(index: int) -> void: Profile.set_max_fps(FPS_LIMITS[index]))
	_fov.value = Profile.field_of_view
	_fov_value.text = "%d°" % Profile.field_of_view
	_fov.value_changed.connect(func(value: float) -> void:
		Profile.set_field_of_view(value)
		_fov_value.text = "%d°" % value)
	_show_fps.button_pressed = Profile.show_fps
	_show_fps.toggled.connect(Profile.set_show_fps)
	# F3 change aussi ce reglage : la case suit.
	Profile.changed.connect(func() -> void: _show_fps.set_pressed_no_signal(Profile.show_fps))
	_voice.toggled.connect(Profile.set_voice_enabled)
	var devices := AudioServer.get_input_device_list()
	for device in devices:
		_mic_option.add_item(tr("System default") if device == "Default" else device)
	_mic_option.select(maxi(devices.find(Profile.mic_device), 0))
	_mic_option.item_selected.connect(func(index: int) -> void: Profile.set_mic_device(devices[index]))
	_mic_gain.value = Profile.mic_gain
	_mic_gain.value_changed.connect(Profile.set_mic_gain)
	_voice_volume.value = Profile.voice_volume
	_voice_volume.value_changed.connect(Profile.set_voice_volume)
	_bobbing.button_pressed = Profile.reduced_bobbing
	_bobbing.toggled.connect(Profile.set_reduced_bobbing)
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
	# Colonne de chat a l'ecran, et messages qui sortent des spectateurs dans la salle.
	_show_chat.button_pressed = Profile.show_chat
	_show_chat.toggled.connect(Profile.set_show_chat)
	_shouts.button_pressed = Profile.crowd_shouts
	_shouts.toggled.connect(Profile.set_crowd_shouts)


## Allume le mode Twitch (carte du menu) et ouvre les parametres sur le champ de la chaine.
func enable_twitch_mode() -> void:
	_twitch_mode.button_pressed = true  # toggled : enregistre, montre le champ, partage la chaine
	open()
	_twitch.grab_focus.call_deferred()
	(_twitch.find_parent("Scroll") as ScrollContainer).ensure_control_visible.call_deferred(_twitch)


## En partie, les autres joueurs lisent aussi cette chaine (Net la partage).
func _on_twitch_entered(text: String) -> void:
	Profile.set_twitch_channel(text)
	Net.send_twitch_channel()


func _on_language_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_language(Profile.LANGUAGES[index])
	language_changed.emit()
