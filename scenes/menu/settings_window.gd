class_name SettingsWindow
extends OsWindow
## Fenetre des parametres du joueur : langue (menu deroulant), volume de la musique et
## des sons, vitesse du regard a la souris, plein ecran, chat vocal (micro, gain, volume des
## voix), balancement de la tete reduit.
## Chaque reglage est applique et enregistre tout de suite (voir Profile) : pas de bouton
## de validation. La scene peut etre posee dans n'importe quel ecran.

## Le joueur a choisi une autre langue : les textes ecrits par code sont a refaire.
signal language_changed

## Nom de chaque langue, ecrit dans cette langue (jamais traduit).
const LANGUAGE_NAMES: Dictionary = {
	"en": "English", "fr": "Français", "zh_CN": "简体中文", "ru": "Русский", "es": "Español",
	"pt_BR": "Português (Brasil)", "de": "Deutsch", "ja": "日本語", "pl": "Polski", "ko": "한국어",
}

@onready var _language: OptionButton = %LanguageOption
@onready var _music: HSlider = %MusicSlider
@onready var _sounds: HSlider = %SoundsSlider
@onready var _mouse: HSlider = %MouseSlider
@onready var _fullscreen: CheckButton = %FullscreenCheck
@onready var _voice: CheckButton = %VoiceCheck
@onready var _mic_option: OptionButton = %MicOption
@onready var _mic_gain: HSlider = %MicGainSlider
@onready var _voice_volume: HSlider = %VoiceVolumeSlider
@onready var _bobbing: CheckButton = %BobbingCheck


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


func _on_language_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_language(Profile.LANGUAGES[index])
	language_changed.emit()
